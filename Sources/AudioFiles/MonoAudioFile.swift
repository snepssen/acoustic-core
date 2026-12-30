#if canImport(AVFoundation)
import AVFoundation
import Foundation

/// A seekable recording read with the system decoder and sample-rate converter.
/// Its channels are averaged before conversion.
public final class MonoAudioFile {
    public enum ReadError: Error {
        case format
        case conversion
        case sampleLimit
    }

    private let url: URL
    private let file: AVAudioFile
    private var hasRead = false
    public let sampleRate: Double
    public let seconds: Double

    public init(_ url: URL) throws {
        let file = try Self.open(url)
        self.url = url
        self.file = file
        sampleRate = file.fileFormat.sampleRate
        seconds = Double(file.length) / file.processingFormat.sampleRate
    }

    /// Reads the whole file from a fresh decoder, or explicitly seeks when a
    /// bound is supplied. Bounds are clipped to the file and rounded down to
    /// source frames. Each read starts a new rate conversion.
    public func samples(rate: Double, from: Double? = nil, to: Double? = nil,
                        blockFrames: UInt32 = 8192, maximumSamples: Int? = nil) throws -> [Float] {
        let seeking = from != nil || to != nil
        let file = !seeking && hasRead ? try Self.open(url) : self.file
        let input = file.processingFormat, duration = Double(file.length) / input.sampleRate
        let start = max(0, from ?? 0)
        guard from?.isNaN != true, start < duration else { return [] }
        let first = AVAudioFramePosition(start * input.sampleRate)
        let last: AVAudioFramePosition
        if let to {
            guard to > start else { return [] }
            last = min(file.length, AVAudioFramePosition(min(to, duration) * input.sampleRate))
        } else {
            last = file.length
        }
        guard first < last else { return [] }
        guard rate.isFinite, rate > 0, blockFrames > 0,
              let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: input.sampleRate,
                                       channels: 1, interleaved: false),
              let output = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate,
                                         channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: mono, to: output),
              let source = AVAudioPCMBuffer(pcmFormat: input, frameCapacity: blockFrames),
              let mixed = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: blockFrames),
              let buffer = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: blockFrames) else {
            throw ReadError.format
        }

        converter.sampleRateConverterQuality = AVAudioQuality.max.rawValue
        // Even a seek to zero can change the first decoded samples of AAC.
        if seeking { file.framePosition = first }
        hasRead = true
        let reader = Reader(file: file, end: last, source: source, mono: mixed)
        var result = [Float]()
        if to != nil {
            let estimate = Double(last - first) * rate / input.sampleRate
            if estimate < Double(Int.max - 16), maximumSamples == nil {
                result.reserveCapacity(Int(estimate) + 16)
            }
        }
        while true {
            try Task.checkCancellation()
            var error: NSError?
            let status = converter.convert(to: buffer, error: &error) { requested, state in
                reader.read(requested, state: state)
            }
            if let error = reader.failure ?? error { throw error }
            if let channel = buffer.floatChannelData?[0] {
                result.append(contentsOf: UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
            }
            if let maximumSamples, result.count > maximumSamples { throw ReadError.sampleLimit }
            switch status {
            case .haveData: continue
            case .endOfStream, .inputRanDry: return result
            case .error: throw ReadError.conversion
            @unknown default: throw ReadError.conversion
            }
        }
    }

    private static func open(_ url: URL) throws -> AVAudioFile {
        try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
    }
}

// AVAudioConverter invokes this input block synchronously on the conversion call.
private final class Reader: @unchecked Sendable {
    let file: AVAudioFile
    let end: AVAudioFramePosition
    let source: AVAudioPCMBuffer
    let mono: AVAudioPCMBuffer
    private(set) var failure: Error?

    init(file: AVAudioFile, end: AVAudioFramePosition, source: AVAudioPCMBuffer, mono: AVAudioPCMBuffer) {
        self.file = file
        self.end = end
        self.source = source
        self.mono = mono
    }

    func read(_ requested: AVAudioPacketCount,
              state: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
        let remaining = end - file.framePosition
        if remaining > 0 {
            do {
                let count = min(remaining, AVAudioFramePosition(min(requested, source.frameCapacity)))
                try file.read(into: source, frameCount: AVAudioFrameCount(count))
                if source.frameLength > 0, let channels = source.floatChannelData, let output = mono.floatChannelData?[0] {
                    let channelCount = Int(source.format.channelCount)
                    for frame in 0..<Int(source.frameLength) {
                        var sample: Float = 0
                        for channel in 0..<channelCount { sample += channels[channel][frame] }
                        output[frame] = sample.isFinite ? sample / Float(channelCount) : 0
                    }
                    mono.frameLength = source.frameLength
                    state.pointee = .haveData
                    return mono
                }
            } catch { failure = error }
        }
        state.pointee = .endOfStream
        return nil
    }
}
#endif
