/// One channel of samples, placed on a longer clock: a separated voice that starts later than its song, for instance.
public struct Recording: Sendable {
    public let samples: [Float]
    /// Where the first sample belongs on the clock. It may be before its start.
    public let origin: Int64
    /// The length of the clock.
    public let sampleCount: Int64

    public init(samples: [Float], origin: Int64 = 0, sampleCount: Int64? = nil) {
        (self.samples, self.origin, self.sampleCount) = (samples, origin, sampleCount ?? Int64(samples.count))
    }

    /// `count` samples from `start` on, silence where there are none. `normalize` brings what there is to mean 0 and variance 1.
    public func window(start: Int64, count: Int, normalize: Bool) -> [Float] {
        var result = [Float](repeating: 0, count: count)
        let lo = max(0, origin, start)
        let hi = min(sampleCount, origin + Int64(samples.count), start + Int64(count))
        guard lo < hi else { return result }
        let sourceRange = Int(lo - origin)..<Int(hi - origin)
        let targetRange = Int(lo - start)..<Int(hi - start)
        if normalize {
            let slice = samples[sourceRange]
            let mean = slice.reduce(Float(0), +) / Float(slice.count)
            let variance = slice.reduce(Float(0)) { $0 + ($1 - mean) * ($1 - mean) } / Float(slice.count)
            let scale = 1 / (variance + 0.0000001).squareRoot()
            for (target, index) in zip(targetRange, sourceRange) { result[target] = (samples[index] - mean) * scale }
        } else {
            result.replaceSubrange(targetRange, with: samples[sourceRange])
        }
        return result
    }
}
