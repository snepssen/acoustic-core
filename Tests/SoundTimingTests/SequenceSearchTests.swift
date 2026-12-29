import AcousticSignal
import SoundTiming
import Testing

struct SequenceSearchTests {
    /// One clear label a frame.
    private func heard(_ frames: [Int]) -> Posteriors {
        Posteriors(labels: ["-", "a", "b", "tʃ", "t", "ɡ"], blankIndex: 0, sampleRate: 1000, firstFrameSample: 0, frameHop: 10,
                   logProbabilities: frames.flatMap { f in (0..<6).map { $0 == f ? Float(-0.01) : -7 } })
    }

    private func find(_ sequence: [Int?], _ frames: [Int], _ range: Range<Int>? = nil) throws -> [ClosedRange<Int>?] {
        try SequenceSearch().find(sequence.map { .init(label: $0) }, in: heard(frames), frames: range)
    }

    @Test func soundsAreFoundInOrder() throws {
        #expect(try find([1, 2, 1], [0, 0, 1, 1, 0, 2, 1, 0]) == [2...3, 5...5, 6...6])
        #expect(try find([1, 1], [0, 1, 0, 1, 0]) == [1...1, 3...3])
        #expect(try find([], [0, 1]).isEmpty)
    }

    @Test func whatWasNotSaidIsLeftOut() throws {
        #expect(try find([1, 2, 1], [0, 1, 0, 1, 0]) == [1...1, nil, 3...3])
        #expect(try find([1, nil, 2], [1, 0, 2]) == [0...0, nil, 2...2])
        // Other sound in between is passed over.
        #expect(try find([1, 2], [1, 0, 3, 3, 0, 2]) == [0...0, 5...5])
    }

    @Test func limitsAreKept() throws {
        let twice = heard([0, 1, 0, 0, 1, 0]), search = SequenceSearch()
        #expect(try search.find([.init(label: 1, from: 30, to: 60)], in: twice) == [4...4])
        #expect(try search.find([.init(label: 1)], in: twice, frames: 0..<3) == [1...1])
        #expect(try search.find([.init(label: 1, expected: 40, pull: 1)], in: twice) == [4...4])
    }

    @Test func wordsAreCutIntoTheRecognisersSounds() {
        let labels = heard([]).labels
        #expect(SequenceSearch.labels(of: "ˈtʃat", in: labels) == [3, 1, 4])
        #expect(SequenceSearch.labels(of: "t͡ʃ ag", in: labels) == [3, 1, 5])
        #expect(SequenceSearch.labels(of: "aʘb", in: labels) == [1, 2] && SequenceSearch.labels(of: "", in: labels).isEmpty)
    }
}
