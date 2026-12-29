import Foundation
import ModelRuntime
import Testing

struct ModelRuntimeTests {
    @Test func aMissingLibraryIsExplained() throws {
        let error = #expect(throws: OnnxError.self) { try OnnxRuntime(library: URL(fileURLWithPath: "/nonexistent/libonnxruntime.dylib")) }
        #expect(error?.errorDescription?.hasPrefix("ONNX Runtime could not be opened: ") == true)
    }

    /// `ACOUSTIC_CORE_ONNX_LIBRARY` names a library to try for real. The model adds a number to itself.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["ACOUSTIC_CORE_ONNX_LIBRARY"] != nil)) func aModelRuns() throws {
        let runtime = try OnnxRuntime(library: URL(fileURLWithPath: ProcessInfo.processInfo.environment["ACOUSTIC_CORE_ONNX_LIBRARY"]!))
        // A Polish letter and a space: such a path has to work on every system.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("dobbel ż \(UUID().uuidString).onnx")
        defer { try? FileManager.default.removeItem(at: file) }
        try Self.doubling.write(to: file)
        let session = try OnnxSession(runtime, model: file, threads: 1)
        for session in [session, try OnnxSession(runtime, data: Self.doubling)] {
            #expect(try session.inputShape("x") == [2, 2])
            let y = try session.run([("x", Tensor(runtime, [1, 2.5, -3, 0] as [Float], shape: [2, 2]))], outputs: ["y"])[0]
            #expect(try y.shape == [2, 2] && y.withElements(Float.self) { Array($0) } == [2, 5, -6, 0])
        }
        #expect(throws: OnnxError.self) { try Tensor(runtime, [1] as [Float], shape: [2]) }
        #expect(throws: OnnxError.self) { try Tensor(runtime, ["a"], shape: [1]) }
        #expect(throws: OnnxError.self) { try session.inputShape("z") }
        try Data("not a model".utf8).write(to: file)
        #expect(throws: OnnxError.self) { try OnnxSession(runtime, model: file) }
    }

    /// y = Add(x, x) on 2 × 2 floats, as ONNX writes it.
    private static var doubling: Data {
        func field(_ number: UInt8, _ content: [UInt8]) -> [UInt8] { [number << 3 | 2, UInt8(content.count)] + content }
        func text(_ number: UInt8, _ value: String) -> [UInt8] { field(number, Array(value.utf8)) }
        func value(_ name: String) -> [UInt8] {
            let side = field(1, [1 << 3, 2]), type = field(1, [1 << 3, 1] + field(2, side + side))
            return text(1, name) + field(2, type)
        }
        let node = text(1, "x") + text(1, "x") + text(2, "y") + text(4, "Add")
        let graph = field(1, node) + text(2, "g") + field(11, value("x")) + field(12, value("y"))
        return Data([1 << 3, 8] + field(7, graph) + field(8, [2 << 3, 13]))
    }
}
