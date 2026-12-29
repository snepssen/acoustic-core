/// What a phoneme recogniser heard: how likely each of its sounds is, frame by frame. Any recogniser that writes IPA
/// and has a blank will do. The model that goes with this package was fitted to wav2vec2-lv-60-espeak-cv-ft, at 20 ms.
public struct Posteriors: Sendable {
    public let labels: [String]
    /// Which label means "nothing new".
    public let blankIndex: Int
    /// Frame positions count samples at this rate from the start of the recording.
    public let sampleRate: Int, firstFrameSample: Int64, frameHop: Int
    /// Natural logarithms, a row of `labels.count` for each frame.
    public let logProbabilities: [Float]

    public init(labels: [String], blankIndex: Int, sampleRate: Int, firstFrameSample: Int64, frameHop: Int, logProbabilities: [Float]) {
        (self.labels, self.blankIndex, self.sampleRate, self.firstFrameSample, self.frameHop, self.logProbabilities) = (labels, blankIndex, sampleRate, firstFrameSample, frameHop, logProbabilities)
    }

    public var frameCount: Int { labels.isEmpty ? 0 : logProbabilities.count / labels.count }
}
