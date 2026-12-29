#if canImport(Accelerate)
import Accelerate
import AcousticSignal
import Foundation

/// Everything the timing needs apart from a phoneme recogniser: a small network, two linear readers, usual sound
/// lengths and settings. One file, versioned and hashed as a whole. It also carries what an app may want for showing
/// the result: `trust` and `spelling`, which nothing in this package reads.
public struct SoundModel: Decodable, Sendable {
    public enum Failure: LocalizedError {
        case model
        public var errorDescription: String? { "The model for sounds inside words is missing or not the expected one." }
    }

    /// The first form judges a cut by the alignment alone (E45). The second also asks the recogniser about each sound (E49).
    public static let schemas = ["protoke.word-sounds-model/1", "protoke.word-sounds-model/2"]

    struct Reader: Decodable, Sendable { let mean: [Double], scale: [Double], weights: [[Double]], bias: [Double] }
    struct Layer: Decodable, Sendable { let inputs: Int, outputs: Int, taps: Int, dilation: Int, weights: [Float], bias: [Float] }
    struct Network: Decodable, Sendable { let mean: [Float], scale: [Float], layers: [Layer], outputs: Int }
    struct Length: Decodable, Sendable { let log: Double, stretch: Double, sd: Double }
    struct Settings: Decodable, Sendable { let sound: Double, edge: Double, loose: Double, length: Double, skip: Double }
    public struct Trust: Decodable, Sendable { public let weights: [Double], limit: Double }

    public let schema: String
    public let method: String
    /// The kinds of sound in the readers' order. "quiet" is the last.
    public let states: [String]
    /// First character of an IPA sound and its kind.
    public let kinds: [String: String]
    public let families: [String: String]
    let network: Network
    let sound: Reader, edge: Reader
    let lengths: [String: Length]
    let settings: Settings
    public let trust: [String: Trust]
    public let spelling: [String: String]
    public internal(set) var performed: Performed? = nil

    public static func load(_ file: URL) throws -> Self {
        let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, size < 20_000_000 else { throw Failure.model }
        let m = try JSONDecoder().decode(Self.self, from: Data(contentsOf: file)), kinds = m.states.dropLast()
        func fits(_ r: Reader, _ width: Int, _ outputs: Int) -> Bool {
            r.mean.count == width && r.scale.count == width && r.weights.count == outputs && r.bias.count == outputs && r.weights.allSatisfy { $0.count == width } && r.scale.allSatisfy { $0 > 0 }
        }
        let n = m.network, last = n.layers.last?.outputs ?? 0, features = Measurements.width
        guard m.schema == Self.schemas[m.performed == nil ? 0 : 1], m.states.count == 11, m.states.last == "quiet", Set(m.kinds.values).isSubset(of: kinds), Set(m.lengths.keys) == Set(kinds),
              Set(m.families.keys) == Set(kinds), n.mean.count == features, n.scale.count == features, n.scale.allSatisfy({ $0 > 0 }), n.layers.first?.inputs == features, n.outputs > 0, n.outputs <= last,
              zip(n.layers, n.layers.dropFirst()).allSatisfy({ $0.outputs == $1.inputs }),
              n.layers.allSatisfy({ $0.weights.count == $0.inputs * $0.outputs * $0.taps && $0.bias.count == $0.outputs && $0.taps % 2 == 1 && (1...64).contains($0.dilation) }),
              fits(m.sound, features + 11 + n.outputs, 11), fits(m.edge, 30 + 11 + n.outputs, 1), m.trust.keys.sorted() == ["sound", "syllable"],
              m.trust.values.allSatisfy({ $0.weights.count == 6 && (0.0...1).contains($0.limit) }), m.lengths.values.allSatisfy({ $0.sd > 0 && $0.stretch > 0 }), m.settings.loose > 0
        else { throw Failure.model }
        if let p = m.performed {
            let facts = SoundFacts.width
            guard p.missing.fits(p.missing.use.count, facts), p.sure.fits(2 * p.sure.use.count, facts), (0.0...1).contains(p.limit) else { throw Failure.model }
        }
        return m
    }

    public func kind(_ sound: String) -> String? {
        if ["tʃ", "dʒ", "tS", "dZ", "ts", "tɕ", "dʑ", "dz"].contains(where: { sound.unicodeScalars.starts(with: $0.unicodeScalars) }) { return "ch" }
        return sound.unicodeScalars.first.flatMap { kinds[String(Character($0))] }
    }
}

extension SoundModel.Network {
    /// The first `outputs` channels as probabilities, a row per frame.
    func run(_ features: [Float], frames: Int, chunk: Int = 4096) throws -> [Float] {
        let width = mean.count, reach = layers.reduce(0) { $0 + $1.taps / 2 * $1.dilation }
        var result = [Float](repeating: 0, count: frames * outputs)
        // Pieces with all the context the network sees, so that they join exactly.
        for begin in stride(from: 0, to: frames, by: chunk) {
            try Task.checkCancellation()
            let end = min(frames, begin + chunk), lo = max(0, begin - reach), hi = min(frames, end + reach), rows = hi - lo
            var x = [Float](repeating: 0, count: rows * width)
            for i in 0..<rows { for k in 0..<width { x[i * width + k] = min(5, max(-5, (features[(lo + i) * width + k] - mean[k]) / scale[k])) } }
            for (index, layer) in layers.enumerated() {
                x = layer.apply(x, rows)
                guard index + 1 < layers.count else { break }
                var power = x.map { -$0 }, count = Int32(power.count)
                vvexpf(&power, power, &count)
                for i in x.indices { x[i] /= 1 + power[i] }
            }
            let all = layers.last!.outputs
            for i in begin..<end { for k in 0..<outputs { result[i * outputs + k] = 1 / (1 + exp(-x[(i - lo) * all + k])) } }
        }
        return result
    }
}

private extension SoundModel.Layer {
    /// A convolution over time with zeros outside. `weights` holds one inputs × outputs table per tap.
    func apply(_ x: [Float], _ rows: Int) -> [Float] {
        var y = [Float](repeating: 0, count: rows * outputs), part = y
        for i in 0..<rows { for k in 0..<outputs { y[i * outputs + k] = bias[k] } }
        for tap in 0..<taps {
            let shift = (tap - taps / 2) * dilation, from = max(0, -shift), to = min(rows, rows - shift)
            guard from < to else { continue }
            let n = to - from
            x.withUnsafeBufferPointer { x in
                weights.withUnsafeBufferPointer { w in
                    vDSP_mmul(x.baseAddress! + (from + shift) * inputs, 1, w.baseAddress! + tap * inputs * outputs, 1, &part, 1, vDSP_Length(n), vDSP_Length(outputs), vDSP_Length(inputs))
                }
            }
            y.withUnsafeMutableBufferPointer { y in
                let row = y.baseAddress! + from * outputs
                vDSP_vadd(row, 1, part, 1, row, 1, vDSP_Length(n * outputs))
            }
        }
        return y
    }
}
#endif
