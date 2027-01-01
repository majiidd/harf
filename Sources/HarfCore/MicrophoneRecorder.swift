import AVFoundation

/// Captures the default microphone as 16 kHz mono.
public final class MicrophoneRecorder {
    private let engine = AVAudioEngine()
    private var observer: NSObjectProtocol?
    private var onAudio: (([Float]) -> Void)?

    public init() {}

    public static func requestAccess(_ completion: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            DispatchQueue.main.async { completion(true) }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                DispatchQueue.main.async { completion(granted) }
            }
        case .denied, .restricted:
            DispatchQueue.main.async { completion(false) }
        @unknown default:
            DispatchQueue.main.async { completion(false) }
        }
    }

    /// `onAudio` is called on an audio thread.
    public func start(onAudio: @escaping ([Float]) -> Void) throws {
        self.onAudio = onAudio
        try startEngine()
        // Plugging in headphones changes the input format: carry on with the new one.
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            guard let self, self.onAudio != nil else { return }
            self.engine.inputNode.removeTap(onBus: 0)
            try? self.startEngine()
        }
    }

    private func startEngine() throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0, let resampler = Resampler(from: format),
              let onAudio else { throw HarfError.noMicrophone }
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in
            onAudio(resampler.convert(buffer))
        }
        engine.prepare()
        do { try engine.start() } catch {
            input.removeTap(onBus: 0)
            throw HarfError.noMicrophone
        }
    }

    public func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        onAudio = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }
}
