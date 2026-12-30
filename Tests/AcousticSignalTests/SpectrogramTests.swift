import Foundation
import Testing
@testable import AcousticSignal

struct SpectrogramTests {
    private func sine(_ hz: Double, rate: Int, seconds: Double, level: Double = 1) -> [Float] {
        (0..<Int(seconds * Double(rate))).map { (i: Int) -> Float in
            let turns: Double = hz * Double(i) / Double(rate)
            return Float(level * sin(2 * Double.pi * turns))
        }
    }

    /// The same noise every time.
    private func noise(_ count: Int) -> [Float] {
        var state: UInt32 = 1
        return (0..<count).map { _ in
            state = state &* 1_664_525 &+ 1_013_904_223
            return Float(state >> 8) / Float(1 << 23) - 1
        }
    }

    @Test(arguments: [16_000, 44_100, 48_000]) func aToneIsWhereItBelongs(rate: Int) throws {
        // On a bin, so that nothing leaks beside the window's own width.
        let hz = Double(rate) / 512 * 40
        let shown = try Spectrogram.analyse(Recording(samples: sine(hz, rate: rate, seconds: 0.5)), rate: rate)
        let frame = shown.frames[shown.frames.count / 2]
        #expect(frame.logMagnitudeDB.count == 257 && frame.logMagnitudeDB.max() == frame.logMagnitudeDB[40])
        #expect(abs(frame.logMagnitudeDB[40]) < 0.01)
        #expect(frame.logMagnitudeDB[100] < -90)
        #expect(abs(Double(frame.centroidHz) - hz) < 1)
        #expect(abs(frame.rms - Float(0.5).squareRoot()) < 0.001 && frame.spectralFlux < 0.001)
        #expect(frame.highFrequencyRatio < 0.001 || hz > 3000)
        #expect(frame.periodicity == nil && frame.pitchHz == nil && frame.bandEnvelope == nil)
    }

    @Test func framesFollowTheClock() throws {
        // A voice that starts 1000 samples into its song.
        let recording = Recording(samples: sine(1000, rate: 16_000, seconds: 0.25), origin: 1000, sampleCount: 8000)
        let whole = try Spectrogram.analyse(recording, rate: 16_000, hop: 160)
        #expect(whole.frames.map(\.centreSample) == (0..<50).map { Int64($0 * 160) })
        #expect(whole.frames[4].rms == 0 && whole.frames[5].rms > 0 && whole.frames[31].rms > 0 && whole.frames[33].rms == 0)
        #expect(whole.frames[0].logMagnitudeDB.allSatisfy { $0 == -120 })
        // A part has the same frames, but for the change since the frame before its first.
        let part = try Spectrogram.analyse(recording, range: 1600..<3200, rate: 16_000, hop: 160)
        #expect(part.frames.count == 10 && part.frames[0].spectralFlux == 0)
        for (a, b) in zip(part.frames, whole.frames[10...]) { #expect(a.centreSample == b.centreSample && a.logMagnitudeDB == b.logMagnitudeDB) }
    }

    @Test func aVoicedSoundHasAPitchAndNoiseHasNone() throws {
        let rate = 16_000
        let low = sine(200, rate: rate, seconds: 0.3, level: 0.2), high = sine(400, rate: rate, seconds: 0.3, level: 0.1)
        let voiced = zip(low, high).map { $0 + $1 }
        var heard = [Spectrogram.Frame]()
        try Spectrogram.visit(Recording(samples: voiced + noise(4800)), rate: rate, spectrum: false, articulation: true) { heard.append($0) }
        #expect(heard.count == 120 && heard.allSatisfy { $0.logMagnitudeDB.isEmpty })
        let tone = heard[30], hiss = heard[90]
        #expect(abs((tone.pitchHz ?? 0) - 200) < 1 && (tone.periodicity ?? 0) > 0.95)
        #expect(hiss.pitchHz == nil && hiss.periodicity == 0)
        #expect(hiss.highFrequencyRatio > 0.4 && tone.highFrequencyRatio < 0.001)
        for frame in [tone, hiss] { #expect(abs((frame.bandEnvelope ?? []).reduce(0, +) - 1) < 0.001) }
        // The strongest change is where one becomes the other.
        let change = heard[1...].max { $0.spectralFlux < $1.spectralFlux }
        #expect(abs((change?.centreSample ?? 0) - 4800) <= 256)
    }

    @Test func whatCannotBeMeasuredIsRefused() {
        let recording = Recording(samples: [0, 1])
        #expect(throws: Spectrogram.Unsupported.self) { try Spectrogram.analyse(recording, rate: 16_000, fftSize: 500) }
        #expect(throws: Spectrogram.Unsupported.self) { try Spectrogram.analyse(recording, rate: 16_000, hop: 0) }
        #expect(throws: Spectrogram.Unsupported.self) { try Spectrogram.analyse(recording, rate: 0) }
    }

    @Test func channelsTellAToneFromNoiseAndSilence() {
        let rate = VoiceChannels.rate
        let sound = sine(500, rate: rate, seconds: 0.5, level: 0.5) + noise(rate / 2) + [Float](repeating: 0, count: rate / 2)
        let heard = VoiceChannels.spectral(sound, frames: sound.count / VoiceChannels.step)
        #expect(heard.level.count == 150 && VoiceChannels.hop == 0.01)
        let tone = 25, hiss = 75, silence = 125
        #expect(abs(heard.centroid[tone] - 500) < 5 && heard.centroid[hiss] > 5000)
        #expect(heard.flatness[tone] < -40 && heard.flatness[hiss] > -6)
        #expect(heard.low[tone] - heard.high[tone] > 60 && heard.high[hiss] > heard.low[hiss])
        #expect(heard.level[silence] < heard.level[tone] - 80)
        // The spectrum rises most where silence or a tone turns into noise.
        let rise = heard.flux.indices.max { heard.flux[$0] < heard.flux[$1] } ?? 0
        #expect(abs(rise - 50) <= 2)
    }

    @Test(arguments: [82.0, 220, 440, 987]) func channelsHearTheNote(hz: Double) {
        let sound = sine(hz, rate: VoiceChannels.pitchRate, seconds: 0.5, level: 0.3) + [Float](repeating: 0, count: 8000)
        let heard = VoiceChannels.pitch(sound, frames: 100)
        #expect(abs(Double(heard.f0[25]) - hz) < hz * 0.01 && heard.voicing[25] > 0.95)
        #expect(heard.f0[80] == 0)
        // Too close to the ends for a whole frame.
        #expect(heard.f0[0] == 0 && heard.voicing[0] == 0 && heard.f0[99] == 0)
    }
}
