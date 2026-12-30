#if canImport(Accelerate)
import Accelerate
#endif
import Foundation

/// The spectrum of a recording, frame by frame, with a few numbers that sum up each frame. Measured, never learned.
public struct Spectrogram: Codable, Sendable {
    public struct Frame: Codable, Sendable {
        /// The middle of the frame, in samples on the recording's clock.
        public let centreSample: Int64
        public let rms: Float
        /// How much of the sound moved to other frequencies since the frame before, 0 to 1. Loudness alone does not count.
        public let spectralFlux: Float
        public let centroidHz: Float
        /// The part of the power from 3 kHz up, 0 to 1.
        public let highFrequencyRatio: Float
        /// Power from zero to half the rate, 0 dB for a sine of full scale. Empty when it was not asked for.
        public let logMagnitudeDB: [Float]
        /// How regularly the sound repeats, 0 where it does not. Nil when it was not asked for, like the next two.
        public let periodicity: Float?
        /// 70 to 520 Hz, nil without a pitch.
        public let pitchHz: Float?
        /// The part of the power below 400 Hz, 900 Hz, 1.7 kHz, 3 kHz, and above.
        public let bandEnvelope: [Float]?
    }

    public struct Unsupported: LocalizedError {
        public let errorDescription: String?
    }

    public let sampleRate: Int
    public let fftSize: Int
    public let hop: Int
    public let frames: [Frame]

    /// Keeps every frame. A second at the default settings is 200 frames of 257 values: use `visit` for long recordings.
    public static func analyse(_ recording: Recording, range: Range<Int64>? = nil, rate: Int, fftSize: Int = 512, hop: Int = 80,
                               articulation: Bool = false) throws -> Self {
        var frames = [Frame]()
        try visit(recording, range: range, rate: rate, fftSize: fftSize, hop: hop, articulation: articulation) { frames.append($0) }
        return Self(sampleRate: rate, fftSize: fftSize, hop: hop, frames: frames)
    }

    /// Hands over one frame after the other and keeps none.
    ///
    /// - Parameters:
    ///   - range: where the frames' middles lie, on the recording's clock. All of it when nil. There is silence around a recording.
    ///   - fftSize: the length of a frame, a power of two from 16 on.
    ///   - spectrum: whether a frame carries `logMagnitudeDB`.
    ///   - articulation: whether it carries `periodicity`, `pitchHz` and `bandEnvelope`.
    public static func visit(_ recording: Recording, range: Range<Int64>? = nil, rate: Int, fftSize: Int = 512, hop: Int = 80,
                             spectrum: Bool = true, articulation: Bool = false, _ body: (Frame) throws -> Void) throws {
        guard rate > 0, hop > 0, fftSize >= 16, fftSize.nonzeroBitCount == 1 else {
            throw Unsupported(errorDescription: "A spectrogram needs a rate and a hop above zero and a power of two from 16 on.")
        }
        let range = range ?? 0..<max(0, recording.sampleCount)
        #if canImport(Accelerate)
        guard let setup = vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(fftSize), .FORWARD) else {
            throw Unsupported(errorDescription: "There is no transform of \(fftSize) samples.")
        }
        defer { vDSP_DFT_DestroySetup(setup) }
        let zeros = [Float](repeating: 0, count: fftSize)
        var real = zeros
        var imaginary = zeros
        var window = zeros
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_DENORM))
        #else
        let transform = RealTransform(size: fftSize)
        let window = (0..<fftSize).map { Float(0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(fftSize))) }
        #endif

        let bins = fftSize / 2 + 1
        let frequencyStep = Float(rate) / Float(fftSize)
        var previous: [Float]?
        for (index, centre) in stride(from: range.lowerBound, to: range.upperBound, by: hop).enumerated() {
            if index.isMultiple(of: 64) { try Task.checkCancellation() }
            let samples = recording.window(start: centre - Int64(fftSize / 2), count: fftSize, normalize: false)
            let rms = sqrt(samples.reduce(Float(0)) { $0 + $1 * $1 } / Float(fftSize))
            let tapered = zip(samples, window).map(*)
            #if canImport(Accelerate)
            vDSP_DFT_Execute(setup, tapered, zeros, &real, &imaginary)
            let power = (0..<bins).map { (real[$0] * real[$0] + imaginary[$0] * imaginary[$0]) }
            #else
            let power = transform.power(tapered.map(Double.init)).map { Float($0) }
            #endif
            let total = power.reduce(0, +)
            let distribution = power.map { total > 0 ? $0 / total : 0 }
            let centroid = distribution.enumerated().reduce(Float(0)) { $0 + Float($1.offset) * frequencyStep * $1.element }
            let highStart = Int(ceil(3000 / frequencyStep))
            let highRatio = distribution.dropFirst(highStart).reduce(0, +)
            let flux = previous.map { zip(distribution, $0).reduce(Float(0)) { $0 + max(0, $1.0 - $1.1) } } ?? 0
            let magnitudeScale = Float(fftSize) * Float(fftSize) / 16
            let logMagnitude = spectrum ? power.map { 10 * log10(max(1e-12, $0 / magnitudeScale)) } : []
            let voiced = articulation && rms >= 0.0015 ? periodicity(samples, rate: rate) : nil
            let envelope: [Float]?
            if articulation {
                let edges = [0, 400, 900, 1700, 3000].map { min(bins, Int(Float($0) / frequencyStep)) } + [bins]
                envelope = zip(edges, edges.dropFirst()).map { distribution[$0..<$1].reduce(0, +) }
            } else { envelope = nil }
            try body(Frame(centreSample: centre, rms: rms, spectralFlux: flux, centroidHz: centroid,
                           highFrequencyRatio: highRatio, logMagnitudeDB: logMagnitude,
                           periodicity: articulation ? voiced?.strength ?? 0 : nil,
                           pitchHz: voiced?.pitch, bandEnvelope: envelope))
            previous = distribution
        }
    }

    private static func periodicity(_ signal: [Float], rate: Int) -> (strength: Float, pitch: Float)? {
        let decimation = max(1, rate / 4000)
        let effective = Float(rate) / Float(decimation)
        let mono = stride(from: 0, to: signal.count, by: decimation).map { signal[$0] }
        let low = max(2, Int(effective / 520)), high = min(mono.count / 2, Int(effective / 70))
        guard low + 2 < high else { return nil }
        var correlations = [Float](repeating: 0, count: high + 1)
        for lag in low...high {
            var dot: Float = 0, a: Float = 0, b: Float = 0
            for i in 0..<(mono.count - lag) {
                let x = mono[i], y = mono[i + lag]
                a += x * x
                b += y * y
                dot += x * y
            }
            if a > 0 && b > 0 { correlations[lag] = dot / sqrt(a * b) }
        }
        let maxCorrelation = correlations.max() ?? 0
        guard maxCorrelation >= 0.40,
              let lag = (low + 1..<high).first(where: { correlations[$0] >= maxCorrelation * 0.90
                  && correlations[$0] >= correlations[$0 - 1] && correlations[$0] >= correlations[$0 + 1] }) else { return nil }
        return (correlations[lag], effective / Float(lag))
    }
}
