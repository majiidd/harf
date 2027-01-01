import AVFoundation

/// Reads the sound of an audio or video file as 16 kHz mono.
final class AudioFileReader {
    let duration: Double
    private let read: () throws -> [Float]?

    init(url: URL) throws {
        // AVAudioFile opens more audio containers (Ogg among them); AVAssetReader also opens video.
        if let source = try? AudioFileSource(url: url) {
            duration = source.duration
            read = source.next
        } else {
            let source = try AssetSource(url: url)
            duration = source.duration
            read = source.next
        }
    }

    /// The next few seconds of audio, or nil at the end.
    func next() throws -> [Float]? { try read() }
}

/// Converts any PCM stream to what tinyasr wants.
final class Resampler {
    static let format = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: Double(SpeechEngine.sampleRate), channels: 1, interleaved: false
    )!
    private let converter: AVAudioConverter

    init?(from format: AVAudioFormat) {
        guard let converter = AVAudioConverter(from: format, to: Resampler.format) else { return nil }
        converter.downmix = true
        self.converter = converter
    }

    /// Converts one buffer; nil flushes what the converter still holds.
    func convert(_ input: AVAudioPCMBuffer?) -> [Float] {
        let ratio = Resampler.format.sampleRate / converter.inputFormat.sampleRate
        let capacity = AVAudioFrameCount(Double(input?.frameLength ?? 0) * ratio) + 4096
        guard let output = AVAudioPCMBuffer(pcmFormat: Resampler.format, frameCapacity: capacity) else { return [] }
        var consumed = false
        converter.convert(to: output, error: nil) { _, status in
            if let input, !consumed {
                consumed = true
                status.pointee = .haveData
                return input
            }
            status.pointee = input == nil ? .endOfStream : .noDataNow
            return nil
        }
        guard let samples = output.floatChannelData?[0] else { return [] }
        return Array(UnsafeBufferPointer(start: samples, count: Int(output.frameLength)))
    }
}

private final class AudioFileSource {
    let duration: Double
    private let file: AVAudioFile
    private let resampler: Resampler
    private var ended = false

    init(url: URL) throws {
        file = try AVAudioFile(forReading: url)
        guard file.length > 0, let resampler = Resampler(from: file.processingFormat) else {
            throw HarfError.unreadableFile
        }
        self.resampler = resampler
        duration = Double(file.length) / file.processingFormat.sampleRate
    }

    func next() throws -> [Float]? {
        guard !ended else { return nil }
        let frames = AVAudioFrameCount(file.processingFormat.sampleRate * 5)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames) else {
            throw HarfError.unreadableFile
        }
        if file.framePosition < file.length { try file.read(into: buffer, frameCount: frames) }
        ended = buffer.frameLength == 0
        return resampler.convert(ended ? nil : buffer)
    }
}

private final class AssetSource {
    let duration: Double
    private let reader: AVAssetReader
    private let output: AVAssetReaderAudioMixOutput

    init(url: URL) throws {
        let asset = AVURLAsset(url: url)
        let (tracks, duration) = try AssetSource.load(asset)
        guard !tracks.isEmpty else { throw HarfError.unreadableFile }
        self.duration = duration
        reader = try AVAssetReader(asset: asset)
        output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: SpeechEngine.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false,
            AVLinearPCMIsBigEndianKey: false,
        ])
        reader.add(output)
        guard reader.startReading() else { throw HarfError.unreadableFile }
    }

    /// Waits for the asset's tracks; called on the engine's own queue, never on the main thread.
    private static func load(_ asset: AVURLAsset) throws -> ([AVAssetTrack], Double) {
        let done = DispatchSemaphore(value: 0)
        var result: Result<([AVAssetTrack], Double), Error> = .failure(HarfError.unreadableFile)
        Task.detached {
            do {
                let tracks = try await asset.loadTracks(withMediaType: .audio)
                result = .success((tracks, try await asset.load(.duration).seconds))
            } catch { result = .failure(HarfError.unreadableFile) }
            done.signal()
        }
        done.wait()
        return try result.get()
    }

    func next() throws -> [Float]? {
        var samples: [Float] = []
        while samples.count < 5 * SpeechEngine.sampleRate, let buffer = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            let bytes = CMBlockBufferGetDataLength(block)
            var chunk = [Float](repeating: 0, count: bytes / MemoryLayout<Float>.size)
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: bytes, destination: &chunk)
            samples += chunk
        }
        if reader.status == .failed { throw HarfError.unreadableFile }
        return samples.isEmpty ? nil : samples
    }
}
