import AcousticSignal
import Foundation

public struct RecognitionError: LocalizedError, Equatable {
    public let errorDescription: String?
    public init(_ description: String) { errorDescription = description }
}

/// How a long recording goes through a model that hears one short window at a time.
///
/// Each window has context on both sides that is heard and thrown away, so the answers join without a seam. Labels that
/// are the same text in two Unicode forms count as one, with their chances added.
public struct WindowPlan: Sendable {
    public let sampleRate: Int, windowSamples: Int, contextSamples: Int
    /// The middle of the model's first frame, and the samples from one frame to the next.
    public let firstBinSample: Int, hop: Int
    public let normalize: Bool
    /// Each text once, in the model's order.
    public let labels: [String]
    public let blankIndex: Int
    private let groups: [Int]

    /// `labels` and `blankIndex` are the model's own.
    public init(sampleRate: Int, windowSamples: Int, contextSamples: Int, firstBinSample: Int, hop: Int, normalize: Bool, labels: [String], blankIndex: Int) {
        (self.sampleRate, self.windowSamples, self.contextSamples, self.firstBinSample, self.hop, self.normalize) = (sampleRate, windowSamples, contextSamples, firstBinSample, hop, normalize)
        var merged = [String](), known = [String: Int]()
        groups = labels.map { label in
            let normalized = label.precomposedStringWithCanonicalMapping
            if let index = known[normalized] { return index }
            known[normalized] = merged.count
            merged.append(normalized)
            return merged.count - 1
        }
        self.labels = merged
        self.blankIndex = groups[blankIndex]
    }

    public var firstFrameSample: Int64 { Int64(firstBinSample % hop) }

    /// `predict` takes one window and gives a row of scores per frame, one for each of the model's own labels, not yet
    /// normalised. The recording has to be at this plan's rate.
    public func posteriors(_ recording: Recording, progress: (Double) -> Void = { _ in }, predict: ([Float]) throws -> [Float]) throws -> Posteriors {
        let core = Int64(windowSamples - 2 * contextSamples), hop = Int64(hop), phase = firstFrameSample, classes = groups.count
        var result = [Float]()
        result.reserveCapacity((Int(recording.sampleCount / hop) + 1) * labels.count)
        var expected = phase
        for start in stride(from: Int64(0), to: recording.sampleCount, by: Int(core)) {
            try Task.checkCancellation()
            let origin = start - Int64(contextSamples)
            let keepUntil = min(start + core, recording.sampleCount)
            let scores = try predict(recording.window(start: origin, count: windowSamples, normalize: normalize))
            let frames = scores.count / classes
            guard scores.count.isMultiple(of: classes), frames > 0, frames <= windowSamples / self.hop + 1 else {
                throw RecognitionError("The model output does not match the manifest frame and label counts.")
            }
            var masses = [Float](repeating: 0, count: labels.count)
            for frame in 0..<frames {
                let bin = origin + Int64(firstBinSample) + Int64(frame) * hop
                if bin < start || bin >= keepUntil { continue }
                guard bin == expected else {
                    throw RecognitionError("Model window timing left a gap in the posterior stream.")
                }
                let row = scores[(frame * classes)..<((frame + 1) * classes)]
                guard row.allSatisfy(\.isFinite), let largest = row.max() else {
                    throw RecognitionError("The model produced a non-finite logit.")
                }
                for index in masses.indices { masses[index] = 0 }
                for (index, logit) in row.enumerated() { masses[groups[index]] += exp(logit - largest) }
                let denominator = log(masses.reduce(0, +))
                for mass in masses { result.append(min(0, max(-1000, log(mass) - denominator))) }
                expected += hop
            }
            guard expected >= keepUntil else {
                throw RecognitionError("Model context is too short to cover its output window.")
            }
            progress(Double(keepUntil) / Double(recording.sampleCount))
        }
        return Posteriors(labels: labels, blankIndex: blankIndex, sampleRate: sampleRate, firstFrameSample: phase, frameHop: self.hop, logProbabilities: result)
    }
}
