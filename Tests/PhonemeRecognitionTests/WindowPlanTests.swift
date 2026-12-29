import AcousticSignal
import Foundation
import Testing
@testable import PhonemeRecognition

struct WindowPlanTests {
    private func plan(normalize: Bool = false, labels: [String] = ["-", "a", "b"]) -> WindowPlan {
        WindowPlan(sampleRate: 100, windowSamples: 40, contextSamples: 10, firstBinSample: 1, hop: 2, normalize: normalize, labels: labels, blankIndex: 0)
    }

    /// Says for each frame how loud its own sample was, so that a frame in the wrong place shows.
    private func echo(_ window: [Float]) -> [Float] { stride(from: 1, to: window.count, by: 2).flatMap { [0, window[$0], 0] } }

    @Test func windowsJoinWithoutASeam() throws {
        let samples = (0..<95).map { Float($0) / 100 }, heard = try plan().posteriors(Recording(samples: samples), predict: echo)
        #expect(heard.frameCount == 47 && heard.firstFrameSample == 1 && heard.frameHop == 2)
        for frame in 0..<47 {
            let sample = Float(frame * 2 + 1) / 100, row = heard.logProbabilities[(frame * 3)..<(frame * 3 + 3)]
            #expect(abs(row[frame * 3 + 1] - row[frame * 3] - sample) < 1e-5)
            #expect(abs(row.reduce(0) { $0 + exp($1) } - 1) < 1e-5)
        }
    }

    @Test func aShiftedVoiceKeepsItsPlaceOnTheClock() throws {
        let voice = [Float](repeating: 1, count: 20)
        for (origin, loud) in [(30, 30..<50), (-10, 0..<10), (90, 90..<95)] {
            let heard = try plan().posteriors(Recording(samples: voice, origin: Int64(origin), sampleCount: 95), predict: echo)
            for frame in 0..<heard.frameCount { #expect((heard.logProbabilities[frame * 3 + 1] - heard.logProbabilities[frame * 3] > 0.5) == loud.contains(frame * 2 + 1)) }
        }
        #expect(Recording(samples: voice, origin: 200, sampleCount: 95).window(start: 0, count: 95, normalize: true).allSatisfy { $0 == 0 })
    }

    @Test func onlyWhatIsThereIsNormalised() {
        let window = Recording(samples: [1, 3, 1, 3]).window(start: -2, count: 8, normalize: true)
        #expect(window[0] == 0 && window[7] == 0 && abs(window[2] + 1) < 1e-4 && abs(window[3] - 1) < 1e-4)
    }

    /// "ç" as one character and as c with a cedilla are one sound. Their chances add up.
    @Test func oneSoundInTwoFormsIsOneLabel() throws {
        let plan = plan(labels: ["c\u{327}", "-", "\u{e7}"])
        #expect(plan.labels.count == 2 && plan.blankIndex == 0)
        let heard = try plan.posteriors(Recording(samples: [Float](repeating: 0, count: 20))) { window in (0..<window.count / 2).flatMap { _ in [Float(0), 0, 0] } }
        #expect(abs(exp(heard.logProbabilities[0]) - 2 / 3) < 1e-5)
    }

    @Test func aModelThatDoesNotFitIsRefused() {
        let sound = Recording(samples: [Float](repeating: 0, count: 95))
        #expect(throws: RecognitionError.self) { try plan().posteriors(sound) { _ in [0, 0] } }
        #expect(throws: RecognitionError.self) { try plan().posteriors(sound) { _ in [] } }
        #expect(throws: RecognitionError.self) { try plan().posteriors(sound) { _ in [Float](repeating: 0, count: 9) } }
        #expect(throws: RecognitionError.self) { try plan().posteriors(sound) { [Float](repeating: .nan, count: $0.count / 2 * 3) } }
        #expect(throws: RecognitionError.self) { try plan().posteriors(sound) { [Float](repeating: 0, count: $0.count * 3) } }
    }

    @Test func theVocabularyHasToBeTheModels() throws {
        func labels(_ text: String) throws -> [String] {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
            defer { try? FileManager.default.removeItem(at: file) }
            try Data(text.utf8).write(to: file)
            return try PhonemeRecogniser.labels(file)
        }
        var names = (0..<392).map { "p\($0)" }
        (names[0], names[5], names[6]) = ("<pad>", "c\u{327}", "\u{e7}")
        let entries: [String] = names.enumerated().map { "\"\($0.element)\": \($0.offset)" }
        let known = "{" + entries.reversed().joined(separator: ", ") + "}"
        let found = try labels(known), plan = PhonemeRecogniser.plan(found)
        #expect(found.count == 392 && found[0] == "<pad>" && found[7] == "p7" && plan.labels.count == 391 && plan.firstFrameSample == 40)
        #expect(throws: RecognitionError.self) { try labels("{\"<pad>\": 0, \"a\": 1}") }
        #expect(throws: RecognitionError.self) { try labels("") }
    }
}
