#if canImport(Accelerate)
import Foundation
import Testing
@testable import SoundTiming

/// These need no model: clear evidence is written by hand, and the timer has to find what was written.
struct SoundTimerTests {
    private static let states = ["ah", "l", "w", "n", "s", "f", "h", "dh", "t", "ch", "quiet"]

    private var model: SoundModel {
        let reader = SoundModel.Reader(mean: [], scale: [], weights: [], bias: [])
        let lengths = Dictionary(uniqueKeysWithValues: Self.states.dropLast().map { ($0, SoundModel.Length(log: -2.5, stretch: 1, sd: 0.4)) })
        return SoundModel(schema: SoundModel.schemas[0], method: "test", states: Self.states, kinds: ["s": "s", "o": "ah", "t": "t"],
                          families: [:], network: .init(mean: [], scale: [], layers: [], outputs: 0), sound: reader, edge: reader, lengths: lengths,
                          settings: .init(sound: 0.5, edge: 0.5, loose: 0.02, length: 0.25, skip: 5), trust: [:], spelling: [:])
    }

    private func evidence(_ parts: [(String, Double)]) -> SoundEvidence {
        var sounds = [Double](), edges = [Double](), last = ""
        for (kind, seconds) in parts {
            for i in 0..<Int((seconds / SoundEvidence.hop).rounded()) {
                sounds += Self.states.map { $0 == kind ? -0.05 : -5 }
                edges.append(i == 0 && kind != last ? 4 : -4)
            }
            last = kind
        }
        return SoundEvidence(sounds: sounds, edges: edges, states: Self.states.count)
    }

    @Test func soundsStartWhereTheyAreHeard() throws {
        let timer = SoundTimer(model: model, evidence: evidence([("quiet", 0.3), ("s", 0.1), ("ah", 0.2), ("t", 0.06), ("quiet", 0.3)]))
        // The stretch is 20 ms off on both sides.
        let found = try #require(timer.time([("s", "s"), ("oʊ", "ah"), ("t", "t")], from: 0.32, to: 0.64)).sounds
        for (sound, start) in zip(found, [0.3, 0.4, 0.6]) { #expect(abs(sound.start - start) < 0.011) }
        #expect(abs(found[2].end - 0.66) < 0.011)
        #expect(zip(found, found.dropFirst()).allSatisfy { $0.end == $1.start })
        #expect(found.allSatisfy { $0.origin == .measured && !$0.missing && $0.sure == nil && $0.range80.0 <= $0.start && $0.start <= $0.range80.1 })
    }

    @Test func aStretchTooShortForItsSoundsHasNoAnswer() {
        let timer = SoundTimer(model: model, evidence: evidence([("quiet", 0.3), ("s", 0.1), ("ah", 0.2), ("quiet", 0.3)]))
        #expect(timer.time([("s", "s"), ("oʊ", "ah")], from: 0.3, to: 0.33) == nil)
        #expect(timer.time([("?", "unknown")], from: 0.3, to: 0.6) == nil)
        #expect(timer.time([], from: 0.3, to: 0.6) == nil)
    }

    @Test func aStartSaysHowItWasFound() {
        var edges = [Double](repeating: -1, count: 100)
        edges[52] = 1
        #expect(SoundTimer.origin(0.25, 0.9, edges) == .measured && SoundTimer.origin(0.1, 0.9, edges) == .inferred)
        #expect(SoundTimer.origin(0.25, 0.2, edges) == .interpolated)
    }

    @Test func voiceOutsideTheNamedStretchesIsReported() {
        #expect(SoundEvidence.runs([false, true, true, true, false, true], 0.015) == [[0.005, 0.02]])
        #expect(SoundEvidence.runs([], 0.01).isEmpty)
    }

    @Test func aFileThatIsNotAModelIsRefused() throws {
        for (content, failure) in [("{}", false), ("", true)] {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
            defer { try? FileManager.default.removeItem(at: file) }
            try Data(content.utf8).write(to: file)
            let error = #expect(throws: (any Error).self) { try SoundModel.load(file) }
            #expect(error is SoundModel.Failure == failure)
        }
    }
}
#endif
