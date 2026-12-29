#if canImport(Accelerate)
import Foundation

/// A sound as it is written (IPA) and its kind in the model's terms, see `SoundModel.kind`.
public typealias Sound = (ipa: String, kind: String)
/// Known sounds right before or after, with their time in seconds. They help at the edge they share.
public typealias Neighbour = (sounds: [Sound], start: Double, end: Double)

/// One sound of a known sequence, in seconds.
public struct TimedSound: Sendable {
    /// How a start was found.
    public enum Origin: String, Sendable {
        /// A change is heard there.
        case measured
        /// The sounds around it place it.
        case inferred
        /// Only usual lengths do. Do not show it as something heard.
        case interpolated
    }

    public let start: Double, end: Double
    /// The chance that the start is within 30 ms, and where it is with 80 % chance.
    public let near: Double, range80: (Double, Double)
    /// How well the sound was heard over its own time: 0 is certain, −7 not at all.
    public let heard: Double
    public let origin: Origin
    /// Probably left out by this speaker. Its times then only say where it would be. Always false with a model of the first form.
    public let missing: Bool
    /// The chance that the start is right, all facts weighed. Nil with a model of the first form.
    public let sure: Double?
}

/// When the sounds of a known sequence are heard, inside a stretch of time that is known roughly.
///
/// The sequence has to come from somewhere: a dictionary, a pronouncer or a person. The stretch may be off by some tens
/// of milliseconds. Nothing here knows about spelling, songs or subtitles.
public struct SoundTimer: Sendable {
    public let model: SoundModel, evidence: SoundEvidence
    private let recognised: RecognisedSounds?

    /// Listens to a whole recording once. Every call of `time` then reads from that.
    public init(model: SoundModel, pcm: [Float], rate: Int, phonemes: Posteriors) throws {
        self.model = model
        evidence = try .measure(pcm, rate: rate, phonemes: phonemes, model: model)
        recognised = model.performed.map { _ in RecognisedSounds(phonemes, model: model) }
    }

    /// Reads from evidence at hand. Without `phonemes` no sound is judged missing.
    public init(model: SoundModel, evidence: SoundEvidence, phonemes: Posteriors? = nil) {
        (self.model, self.evidence) = (model, evidence)
        recognised = model.performed == nil ? nil : phonemes.map { RecognisedSounds($0, model: model) }
    }

    /// The sounds in order, each ending where the next begins. Nil when the stretch is too short to hold them.
    /// `crowding` says how fast they follow each other: 1 is 100 ms each, 2 is 200 ms or slower.
    public func time(_ sounds: [Sound], from start: Double, to end: Double, after left: Neighbour? = nil, before right: Neighbour? = nil) -> (sounds: [TimedSound], crowding: Double)? {
        let kinds = sounds.map(\.kind), alignment = SoundAlignment(model: model, evidence: evidence)
        guard end - start >= 0.02 * Double(kinds.count), kinds.allSatisfy(model.lengths.keys.contains),
              let place = alignment.place(kinds, start, end, before: left?.sounds.last?.kind, after: right?.sounds.first?.kind) else { return nil }
        let judged = recognised.flatMap { recognised in
            model.performed?.judge(SoundFacts(alignment: alignment, phones: recognised).rows(sounds, start, end, place, left: left, right: right), kinds)
        }
        return (kinds.indices.map { k in
            TimedSound(start: place.at[k], end: place.at[k + 1], near: place.near[k], range80: Self.range(place.belief[k], place.times), heard: place.heard[k],
                       origin: Self.origin(place.at[k], place.near[k], evidence.edges), missing: judged?.missing[k] ?? false, sure: judged?.sure[k])
        }, place.crowding)
    }

    static func range(_ belief: [Double], _ times: [Double]) -> (Double, Double) {
        let whole = max(belief.reduce(0, +), 1e-12)
        func at(_ share: Double) -> Double {
            var sum = 0.0
            for (i, v) in belief.enumerated() { sum += v; if sum / whole >= share { return times[i] } }
            return times.last!
        }
        return (at(0.1), at(0.9))
    }

    static func origin(_ time: Double, _ near: Double, _ edges: [Double]) -> TimedSound.Origin {
        guard near >= 0.3 else { return .interpolated }
        let i = Int((time / SoundEvidence.hop).rounded(.toNearestOrEven)), a = max(0, i - 3), b = min(edges.count, i + 4)
        return a < b && edges[a..<b].contains { $0 > 0 } ? .measured : .inferred
    }
}
#endif
