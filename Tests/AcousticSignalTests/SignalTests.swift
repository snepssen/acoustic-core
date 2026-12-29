import Foundation
import Testing
@testable import AcousticSignal

struct SignalTests {
    /// The spectrum added up term by term.
    private func slow(_ signal: [Double], _ size: Int) -> [Double] {
        (0...size / 2).map { bin in
            var real = 0.0, imaginary = 0.0
            for (n, value) in signal.enumerated() {
                let angle = -2 * Double.pi * Double(bin * n % size) / Double(size)
                real += value * cos(angle); imaginary += value * sin(angle)
            }
            return real * real + imaginary * imaginary
        }
    }

    @Test func powerIsTheSquaredSpectrum() {
        let signal = (0..<64).map { sin(Double($0) * 0.7) + 0.25 * cos(Double($0 * $0)) }
        for (a, b) in zip(RealTransform(size: 64).power(signal), slow(signal, 64)) { #expect(abs(a - b) < 1e-9) }
    }

    #if canImport(Accelerate)
    @Test(arguments: [64, 45, 250, 243]) func anyLengthIsTransformedExactly(size: Int) {
        let signal = (0..<size).map { sin(Double($0) * 0.7) + 0.25 * cos(Double($0 * $0)) }, transform = AnyLengthTransform(size)
        transform.forward(signal.map(Float.init))
        for (bin, power) in slow(signal, size).enumerated() { #expect(abs(Double(transform.power(bin)) - power) < 1e-2 * max(1, power)) }
    }

    /// 220 Hz with overtones from 0.2 s to 0.4 s, silence around it.
    private func note(_ rate: Int) -> [Float] {
        (0..<rate * 3 / 5).map { i in
            let t = Double(i) / Double(rate)
            return (0.2..<0.4).contains(t) ? Float((1...5).reduce(0) { $0 + sin(2 * .pi * 220 * Double($1) * t) / Double($1) } * 0.2) : 0
        }
    }

    @Test(arguments: [16_000, 44_100, 48_000]) func pitchIsHeardAtEveryRate(rate: Int) throws {
        let track = try PitchTrack.analyse(note(rate), rate: rate), voiced = track.hz.filter { $0 > 0 }.sorted()
        #expect(abs(Double(voiced[voiced.count / 2]) - 220) < 1)
        #expect(track.hz[..<10].allSatisfy { $0 == 0 })
    }

    @Test func measurementsRiseAndFallWithTheSound() throws {
        let data = try Measurements.measure(note(24_000), rate: 24_000, chunk: 64) { _ in }, width = Measurements.width
        #expect(data.hop == 60 && data.frames == 240 && data.features.count == data.frames * width)
        func value(_ time: Double, _ column: Int) -> Float { data.features[Int(time / 0.0025) * width + column] }
        // Level and voicing in the middle window, inside the note and outside it.
        #expect(value(0.3, 30) > -10 && value(0.08, 30) == -80 && value(0.3, 90) == 1 && value(0.08, 90) == 0)
        #expect(abs(value(0.3, 91) * 500 - 220) < 1)
        // The strongest attack is where it starts, the strongest release where it ends.
        func strongest(_ column: Int) -> Double { Double((0..<data.frames).max { data.features[$0 * width + column] < data.features[$1 * width + column] }!) * 0.0025 }
        #expect(abs(strongest(2) - 0.2) < 0.01 && abs(strongest(3) - 0.4) < 0.01)
        // The size of the pieces changes nothing.
        #expect(try Measurements.measure(note(24_000), rate: 24_000, chunk: 7) { _ in }.features == data.features)
    }
    #endif
}
