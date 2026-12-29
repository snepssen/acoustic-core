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

    /// Weights in a file of their own, in folders with letters many computers do not have in their alphabet. On Windows
    /// `ACOUSTIC_CORE_TEST_FOLDERS` adds drives with and without short names, separated by semicolons.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["ACOUSTIC_CORE_ONNX_LIBRARY"] != nil)) func aModelInTwoFilesRunsFromAnyFolder() throws {
        let environment = ProcessInfo.processInfo.environment, runtime = try OnnxRuntime(library: URL(fileURLWithPath: environment["ACOUSTIC_CORE_ONNX_LIBRARY"]!))
        let places = [FileManager.default.temporaryDirectory] + (environment["ACOUSTIC_CORE_TEST_FOLDERS"] ?? "").split(separator: ";").map { URL(fileURLWithPath: String($0)) }
        for place in places {
            for name in ["plain", "Łukasz żółć", "音楽 🎵"] {
                let folder = place.appendingPathComponent(UUID().uuidString).appendingPathComponent(name), model = folder.appendingPathComponent("model.onnx")
                defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try Self.adding.write(to: model)
                try [Float]([10, 20, 30, 40]).withUnsafeBytes { try Data($0).write(to: folder.appendingPathComponent("weights.bin")) }
                for (way, open) in [("path", { try OnnxSession(runtime, model: model) }), ("memory", { try OnnxSession(runtime, data: Self.adding, beside: folder) })] {
                    do {
                        let y = try open().run([("x", Tensor(runtime, [1, 2, 3, 4] as [Float], shape: [2, 2]))], outputs: ["y"])[0]
                        #expect(try y.withElements(Float.self) { Array($0) } == [11, 22, 33, 44])
                    } catch { Issue.record("\(way), \(name), \(place.path): \(error.localizedDescription)") }
                }
            }
        }
    }

    private static func field(_ number: UInt8, _ content: [UInt8]) -> [UInt8] { [number << 3 | 2, UInt8(content.count)] + content }
    private static func text(_ number: UInt8, _ value: String) -> [UInt8] { field(number, Array(value.utf8)) }

    /// A graph with one node on 2 × 2 floats, as ONNX writes it.
    private static func model(_ inputs: [String], weights: [UInt8] = []) -> Data {
        func value(_ name: String) -> [UInt8] {
            let side = field(1, [1 << 3, 2]), type = field(1, [1 << 3, 1] + field(2, side + side))
            return text(1, name) + field(2, type)
        }
        let node = inputs.flatMap { text(1, $0) } + text(2, "y") + text(4, "Add")
        let graph = field(1, node) + text(2, "g") + weights + field(11, value("x")) + field(12, value("y"))
        return Data([1 << 3, 8, 7 << 3 | 2] + length(graph.count) + graph + field(8, [2 << 3, 13]))
    }

    private static func length(_ count: Int) -> [UInt8] { count < 128 ? [UInt8(count)] : [UInt8(count & 127 | 128), UInt8(count >> 7)] }

    /// y = x + x
    private static var doubling: Data { model(["x", "x"]) }

    /// y = x + w, with w in weights.bin
    private static var adding: Data {
        let where_ = field(13, text(1, "location") + text(2, "weights.bin")) + field(13, text(1, "length") + text(2, "16"))
        return model(["x", "w"], weights: field(5, [1 << 3, 2, 1 << 3, 2, 2 << 3, 1] + text(8, "w") + where_ + [14 << 3, 1]))
    }
}
