import AcousticSignal
import Foundation

/// Which part of a recording belongs to which sound of a long known sequence: a line, a scene, a whole song.
///
/// This is the coarse step. It says roughly where every sound was heard, to a frame of the recogniser, and leaves out what
/// was not said. `SoundTimer` then finds the exact edges of one word. What is heard and not in the sequence is passed over.
public struct SequenceSearch: Sendable {
    public struct Target: Sendable {
        /// The recogniser's label, nil when it has none for this sound.
        public var label: Int?
        /// Samples between which the sound has to be, on the recogniser's clock.
        public var from: Int64, to: Int64
        /// A sound may be expected at a moment: up to `pull` better there, fading over a second.
        public var expected: Int64?, pull: Float

        public init(label: Int?, from: Int64 = 0, to: Int64 = .max, expected: Int64? = nil, pull: Float = 0) {
            (self.label, self.from, self.to, self.expected, self.pull) = (label, from, to, expected, pull)
        }
    }

    /// What leaving a sound out costs, in natural logarithms.
    public var skip: Float = 5
    /// The most that a frame of other sound may cost.
    public var other: Float = -2.25

    public init() {}

    /// The frames of each target, in order, or nil for one that was not heard. `frames` limits the search.
    public func find(_ targets: [Target], in heard: Posteriors, frames: Range<Int>? = nil) throws -> [ClosedRange<Int>?] {
        enum Step { static let none: UInt8 = 0, stay: UInt8 = 1, fromGap: UInt8 = 2, fromSound: UInt8 = 3, skip: UInt8 = 4, finish: UInt8 = 5 }
        let range = (frames ?? 0..<heard.frameCount).clamped(to: 0..<heard.frameCount), count = range.count, states = targets.count * 2 + 1, labels = heard.labels.count
        guard !targets.isEmpty, count > 0 else { return .init(repeating: nil, count: targets.count) }
        guard states <= 160_000_000 / (count + 1) else { throw SequenceTooLong() }
        var before = [Float](repeating: -.infinity, count: states), now = before, trace = [UInt8](repeating: 0, count: (count + 1) * states)
        before[0] = 0
        for i in targets.indices { before[2 * i + 2] = before[2 * i] - skip; trace[2 * i + 2] = Step.skip }
        for step in 0..<count {
            if step.isMultiple(of: 64) { try Task.checkCancellation() }
            let row = (step + 1) * states, at = (range.lowerBound + step) * labels
            let start = heard.firstFrameSample + Int64(range.lowerBound + step) * Int64(heard.frameHop), end = start + Int64(heard.frameHop)
            // Silence is cheap. Other sound costs something, but can be passed.
            let gapScore = max(heard.logProbabilities[at + heard.blankIndex], other)
            now[0] = before[0] + gapScore
            trace[row] = Step.stay
            for i in targets.indices {
                let gap = 2 * i, sound = gap + 1, next = gap + 2, target = targets[i]
                now[sound] = -.infinity
                if let label = target.label, start >= target.from, end <= target.to {
                    var bonus: Float = 0
                    if let expected = target.expected, target.pull > 0 { bonus = target.pull * Float(max(0, 1 - Double(abs(start - expected)) / Double(heard.sampleRate))) }
                    var best = before[sound], way = Step.stay
                    if before[gap] + bonus > best { best = before[gap] + bonus; way = Step.fromGap }
                    if i > 0, label != targets[i - 1].label, before[sound - 2] + bonus > best { best = before[sound - 2] + bonus; way = Step.fromSound }
                    now[sound] = best + heard.logProbabilities[at + label]
                    trace[row + sound] = way
                }
                // Leaving a sound takes a frame, so the same sound twice needs something between.
                let wait = before[next] + gapScore, finish = before[sound] + gapScore, left = now[gap] - skip
                if finish > wait && finish >= left { now[next] = finish; trace[row + next] = Step.finish }
                else if left > wait { now[next] = left; trace[row + next] = Step.skip }
                else { now[next] = wait; trace[row + next] = Step.stay }
            }
            swap(&before, &now)
        }
        var state = states - 1, best = before[state], left = count
        for i in targets.indices {
            let score = before[2 * i + 1] - Float(targets.count - i - 1) * skip
            if score > best { best = score; state = 2 * i + 1 }
        }
        var found = [ClosedRange<Int>?](repeating: nil, count: targets.count)
        while left > 0 || state > 0 {
            let way = trace[left * states + state]
            if state.isMultiple(of: 2) {
                if way == Step.skip { state -= 2 } else { if way == Step.finish { state -= 1 }; left -= 1 }
            } else {
                let frame = range.lowerBound + left - 1, i = state / 2
                found[i] = frame...(found[i]?.upperBound ?? frame)
                left -= 1
                if way == Step.fromGap { state -= 1 }
                if way == Step.fromSound { state -= 2 }
            }
        }
        return found
    }

    /// A word as a pronouncer writes it, cut into the recogniser's own sounds: the longest that fits, one after another.
    /// Stress and joining marks are dropped, and so is what the recogniser has no label for.
    public static func labels(of ipa: String, in labels: [String]) -> [Int] {
        var known = [String: Int](), longest = 1
        for (i, label) in labels.enumerated() where !label.hasPrefix("<") { known[label] = i; longest = max(longest, label.unicodeScalars.count) }
        let text = Array(ipa.precomposedStringWithCanonicalMapping.replacingOccurrences(of: "g", with: "ɡ").unicodeScalars.filter { !"ˈˌ͜͡‿|".unicodeScalars.contains($0) && !$0.properties.isWhitespace && $0.value != 0x200D })
        var out = [Int](), i = 0
        search: while i < text.count {
            for n in stride(from: min(longest, text.count - i), through: 1, by: -1) {
                if let label = known[String(String.UnicodeScalarView(text[i..<(i + n)]))] { out.append(label); i += n; continue search }
            }
            i += 1
        }
        return out
    }
}

public struct SequenceTooLong: LocalizedError {
    public var errorDescription: String? { "This sequence is too long to search at once. Search it in parts." }
}
