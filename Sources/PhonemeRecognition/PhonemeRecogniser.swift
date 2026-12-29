import AcousticSignal
import Foundation
import ModelRuntime

/// Which phonemes are heard when: wav2vec2-lv-60-espeak-cv-ft, 392 IPA labels, a row every 20 ms, on the CPU.
///
/// The model is Meta's, fine-tuned for eSpeak's phonemes, Apache-2.0. The file is
/// `onnx/model_quantized.onnx` with its `vocab.json` from `onnx-community/wav2vec2-lv-60-espeak-cv-ft-ONNX`.
/// Nothing is downloaded here. An app fetches both files and compares them with the checksums below.
public final class PhonemeRecogniser {
    public static let modelSHA256 = "3d1479b5c70836645a4310902479f7f7e8bbc8c16c58745d918804f4f6f9d120"
    public static let vocabularySHA256 = "d732ab2456c0c017930001dc9af0b41b3b93d25b2eb9740bf9d925508d7d87d0"
    public static let revision = "0c57084ff1713c6ab2edd62ff710176c705f2a27"
    public static let input = "input_values", output = "logits"

    public let plan: WindowPlan
    private let session: OnnxSession

    /// `optimised` false runs the model's operations exactly as they were saved.
    public init(_ runtime: OnnxRuntime, model: URL, vocabulary: URL, threads: Int? = 4, optimised: Bool = true) throws {
        plan = Self.plan(try Self.labels(vocabulary))
        session = try OnnxSession(runtime, model: model, threads: threads, optimised: optimised)
    }

    /// 16 s windows with 2 s of context on both sides.
    public static func plan(_ labels: [String]) -> WindowPlan {
        WindowPlan(sampleRate: 16_000, windowSamples: 256_000, contextSamples: 32_000, firstBinSample: 40, hop: 320, normalize: true, labels: labels, blankIndex: 0)
    }

    /// The labels in the model's order.
    public static func labels(_ vocabulary: URL) throws -> [String] {
        // Swift dictionaries collapse canonical equivalents. Extract the pinned
        // JSON object's entries first so both original class indices survive.
        let contents = try String(contentsOf: vocabulary, encoding: .utf8)
        let entries = contents.matches(of: /("(?:[^"\\]|\\.)*")\s*:\s*(\d+)/)
        let ordered = try entries.map { entry in
            (key: try JSONDecoder().decode(String.self, from: Data(entry.1.utf8)), value: Int(entry.2) ?? -1)
        }.sorted { $0.value < $1.value }
        guard ordered.map(\.value) == Array(0..<392), ordered.first?.key == "<pad>" else {
            throw RecognitionError("The IPA vocabulary labels do not match the model.")
        }
        return ordered.map(\.key)
    }

    /// Listens to a whole recording at 16 kHz.
    public func listen(_ recording: Recording, progress: (Double) -> Void = { _ in }) throws -> Posteriors {
        try plan.posteriors(recording, progress: progress, predict: predict)
    }

    /// The model's own scores for one window.
    public func predict(_ window: [Float]) throws -> [Float] {
        let result = try session.run([(Self.input, Tensor(session.runtime, window, shape: [1, window.count]))], outputs: [Self.output])[0]
        guard result.shape.count == 3, result.shape[0] == 1, result.shape[1] > 0, result.shape[1] <= plan.windowSamples / plan.hop + 1, result.shape[2] == 392 else {
            throw RecognitionError("The ONNX logits must have shape [1, frames, labels].")
        }
        return try result.withElements(Float.self) { Array($0) }
    }
}
