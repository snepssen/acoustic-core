// swift-tools-version: 6.0
import PackageDescription

// acoustic-core: what is in a sound, and when. No songs, lyrics or apps in here.
//
// It comes from Protoke, where it times the sounds inside sung words. Pieces move
// here one at a time, each as its own minor tag, and only when Protoke's results
// are the same with them as without: AcousticSignal is 0.1.0, SoundTiming 0.2.0.
//
// Models are not in this package. An app names the file and checks it.
//
// The measurements use Accelerate. On other systems both modules build and hold
// the portable parts alone (RealTransform, Posteriors).
let package = Package(
    name: "AcousticCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "AcousticSignal", targets: ["AcousticSignal"]),
        .library(name: "SoundTiming", targets: ["SoundTiming"]),
    ],
    targets: [
        // Level, colour, attack, release, voicing and pitch. Measured, never learned.
        .target(name: "AcousticSignal"),
        .testTarget(name: "AcousticSignalTests", dependencies: ["AcousticSignal"]),
        // Where each sound of a known sequence starts and ends, and how sure that is.
        .target(name: "SoundTiming", dependencies: ["AcousticSignal"]),
        .testTarget(name: "SoundTimingTests", dependencies: ["SoundTiming"]),
    ]
)
