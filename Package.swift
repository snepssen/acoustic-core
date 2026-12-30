// swift-tools-version: 6.0
import PackageDescription

// acoustic-core: what is in a sound, and when. No songs, lyrics or apps in here.
//
// It comes from Protoke, where it times the sounds inside sung words. Pieces move
// here one at a time, each as its own minor tag, and only when Protoke's results
// are the same with them as without: AcousticSignal is 0.1.0, SoundTiming 0.2.0,
// PhonemeRecognition with ModelRuntime 0.3.0.
//
// Models are not in this package. An app names the file and checks it.
//
// Recognition, Spectrogram and VoiceChannels run on macOS, Linux and Windows. The measurements
// and SoundTiming use Accelerate: elsewhere they build and hold their portable parts alone.
let package = Package(
    name: "AcousticCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "AudioFiles", targets: ["AudioFiles"]),
        .library(name: "AcousticSignal", targets: ["AcousticSignal"]),
        .library(name: "ModelRuntime", targets: ["ModelRuntime"]),
        .library(name: "PhonemeRecognition", targets: ["PhonemeRecognition"]),
        .library(name: "SoundTiming", targets: ["SoundTiming"]),
    ],
    targets: [
        .target(name: "AudioFiles"),
        .testTarget(name: "AudioFilesTests", dependencies: ["AudioFiles"]),
        // Level, colour, attack, release, voicing and pitch. Measured, never learned.
        .target(name: "AcousticSignal"),
        .testTarget(name: "AcousticSignalTests", dependencies: ["AcousticSignal"]),
        // ONNX Runtime, opened at run time from the library an app names. Never linked.
        .target(name: "CModelRuntime", exclude: ["LICENSE", "README.md"], linkerSettings: [.linkedLibrary("dl", .when(platforms: [.linux]))]),
        .target(name: "ModelRuntime", dependencies: ["CModelRuntime"]),
        .testTarget(name: "ModelRuntimeTests", dependencies: ["ModelRuntime"]),
        // Which phonemes are heard when.
        .target(name: "PhonemeRecognition", dependencies: ["AcousticSignal", "ModelRuntime"]),
        .testTarget(name: "PhonemeRecognitionTests", dependencies: ["PhonemeRecognition"]),
        // Where each sound of a known sequence starts and ends, and how sure that is.
        .target(name: "SoundTiming", dependencies: ["AcousticSignal"]),
        .testTarget(name: "SoundTimingTests", dependencies: ["SoundTiming"]),
    ]
)
