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
        // A Polish letter and a space: such a name has to work on every system.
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

    /// Weights in a file of their own, in folders and under names with letters many computers do not have. On Windows
    /// `ACOUSTIC_CORE_TEST_FOLDERS` adds drives with and without short names, separated by semicolons.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["ACOUSTIC_CORE_ONNX_LIBRARY"] != nil)) func aModelInTwoFilesRunsFromAnyFolder() throws {
        let environment = ProcessInfo.processInfo.environment, runtime = try OnnxRuntime(library: URL(fileURLWithPath: environment["ACOUSTIC_CORE_ONNX_LIBRARY"]!))
        let places = [FileManager.default.temporaryDirectory] + (environment["ACOUSTIC_CORE_TEST_FOLDERS"] ?? "").split(separator: ";").map { URL(fileURLWithPath: String($0)) }
        for place in places {
            for (name, file) in [("plain", "model"), ("Łukasz żółć", "model"), ("plain", "żółć"), ("音楽 🎵", "音 ż")] {
                let folder = place.appendingPathComponent(UUID().uuidString).appendingPathComponent(name), model = folder.appendingPathComponent(file + ".onnx")
                defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try Self.adding.write(to: model)
                try [Float]([10, 20, 30, 40]).withUnsafeBytes { try Data($0).write(to: folder.appendingPathComponent("weights.bin")) }
                for way in ["path", "memory"] {
                    do {
                        let session = try way == "path" ? OnnxSession(runtime, model: model) : OnnxSession(runtime, data: Self.adding, beside: folder)
                        let y = try session.run([("x", Tensor(runtime, [1, 2, 3, 4] as [Float], shape: [2, 2]))], outputs: ["y"])[0]
                        #expect(try y.withElements(Float.self) { Array($0) } == [11, 22, 33, 44])
                    } catch { Issue.record("\(way), \(name)/\(file), \(place.path): \(error.localizedDescription)") }
                }
            }
        }
    }

    private static func field(_ number: UInt8, _ content: [UInt8]) -> [UInt8] { [number << 3 | 2, UInt8(content.count)] + content }
    private static func text(_ number: UInt8, _ value: String) -> [UInt8] { field(number, Array(value.utf8)) }

    /// A graph with one node on 2 × 2 floats, as ONNX writes it.
    private static func model(_ inputs: [String], weights: [UInt8] = []) -> Data {
        let side: [UInt8] = field(1, [1 << 3, 2])
        var tensor: [UInt8] = [1 << 3, 1]
        tensor += field(2, side + side)
        let type: [UInt8] = field(2, field(1, tensor))
        var graph: [UInt8] = []
        var node: [UInt8] = inputs.flatMap { text(1, $0) }
        node += text(2, "y")
        node += text(4, "Add")
        graph += field(1, node)
        graph += text(2, "g")
        graph += weights
        graph += field(11, text(1, "x") + type)
        graph += field(12, text(1, "y") + type)
        var model: [UInt8] = [1 << 3, 8, 7 << 3 | 2]
        model += length(graph.count)
        model += graph
        model += field(8, [2 << 3, 13])
        return Data(model)
    }

    private static func length(_ count: Int) -> [UInt8] { count < 128 ? [UInt8(count)] : [UInt8(count & 127 | 128), UInt8(count >> 7)] }

    /// y = x + x
    private static var doubling: Data { model(["x", "x"]) }

    /// y = x + w, with w in weights.bin
    private static var adding: Data {
        var weights: [UInt8] = [1 << 3, 2, 1 << 3, 2, 2 << 3, 1]
        weights += text(8, "w")
        weights += field(13, text(1, "location") + text(2, "weights.bin"))
        weights += field(13, text(1, "length") + text(2, "16"))
        weights += [14 << 3, 1]
        return model(["x", "w"], weights: field(5, weights))
    }
}
