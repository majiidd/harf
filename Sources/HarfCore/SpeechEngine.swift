import CTinyASR
import Foundation

/// A loaded recognition model. Sessions keep a reference, so it is freed only once nothing uses it.
final class LoadedModel {
    let file: String
    let pointer: OpaquePointer

    init(file: String, pointer: OpaquePointer) {
        self.file = file
        self.pointer = pointer
    }

    deinit { tinyasr_free(pointer) }
}

public struct Detection: Equatable {
    public let code: String
    public let probability: Float
}

/// Owns the tinyasr models. All work happens on `queue`; nothing here leaves the Mac.
public final class SpeechEngine {
    public static let sampleRate = 16_000

    let queue = DispatchQueue(label: "harf.engine", qos: .userInitiated)
    private let store: ModelStore
    private var models: [LoadedModel] = []  // most recently used first
    private var detector: OpaquePointer?
    private var unload: DispatchWorkItem?

    private static let performanceCores: UInt32 = {
        var cores: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let found = sysctlbyname("hw.perflevel0.physicalcpu", &cores, &size, nil, 0) == 0
        return UInt32(found ? min(max(cores, 1), 4) : 2)
    }()

    public init(store: ModelStore) {
        self.store = store
    }

    deinit { tinylid_free(detector) }

    /// Loads what the next dictation needs, so that the first words appear sooner.
    public func prepare(code: String) {
        queue.async {
            _ = try? self.model(for: code)
            _ = try? self.loadDetector()
            self.scheduleUnload()
        }
    }

    // MARK: On `queue`

    /// Frees the models after a few idle minutes: a menu bar app should not hold 200 MB forever.
    func scheduleUnload() {
        unload?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.models = []
            tinylid_free(self.detector)
            self.detector = nil
        }
        unload = work
        queue.asyncAfter(deadline: .now() + 180, execute: work)
    }

    func cancelUnload() { unload?.cancel() }

    func model(for code: String) throws -> LoadedModel {
        guard let file = store.catalog.language(Catalog.base(of: code))?.model else {
            throw HarfError.modelMissing(code)
        }
        if let index = models.firstIndex(where: { $0.file == file.file }) {
            let model = models.remove(at: index)
            models.insert(model, at: 0)
            return model
        }
        var message = [CChar](repeating: 0, count: 512)
        guard let pointer = tinyasr_load_file(
            try store.path(named: file.file), try store.path(named: "silero_vad.onnx"), &message, message.count
        ) else { throw HarfError.engine(String(cString: message)) }
        tinyasr_set_threads(pointer, SpeechEngine.performanceCores)
        // Paragraphs are a nicety: without this model the text is still right.
        if let paragraphs = try? store.path(named: "tinypar.tpar") {
            tinyasr_set_para_file(pointer, paragraphs, &message, message.count)
        }
        let model = LoadedModel(file: file.file, pointer: pointer)
        models.insert(model, at: 0)
        if models.count > 2 { models.removeLast() }
        return model
    }

    private func loadDetector() throws -> OpaquePointer {
        if let detector { return detector }
        let model = try Data(contentsOf: URL(fileURLWithPath: store.path(named: "tinylid.bin")))
        let vad = try Data(contentsOf: URL(fileURLWithPath: store.path(named: "silero_vad.onnx")))
        let loaded = model.withUnsafeBytes { tinylid_load($0.bindMemory(to: UInt8.self).baseAddress, $0.count) }
        guard let loaded else { throw HarfError.engine("tinylid") }
        _ = vad.withUnsafeBytes { tinylid_set_vad(loaded, $0.bindMemory(to: UInt8.self).baseAddress, $0.count) }
        detector = loaded
        return loaded
    }

    /// Seconds of speech in the audio, without music, noise and silence.
    func speechSeconds(in audio: ArraySlice<Float>) throws -> Double {
        let detector = try loadDetector()
        var speech = [Float](repeating: 0, count: max(audio.count, 1))
        let count = audio.withUnsafeBufferPointer { tinylid_speech(detector, $0.baseAddress, $0.count, &speech) }
        return Double(max(count, 0)) / Double(SpeechEngine.sampleRate)
    }

    /// Which of `candidates` is spoken; nil when there is no speech.
    func detect(_ audio: ArraySlice<Float>, candidates: [String]) throws -> Detection? {
        let detector = try loadDetector()
        // tinylid tells the Kurdish dialects apart by sound, if asked for plain "ku".
        let list = candidates.map { $0.hasPrefix("ku-") ? "ku" : $0 }.joined(separator: ",")
        var code = [CChar](repeating: 0, count: 32)
        var probability: Float = 0
        let found = audio.withUnsafeBufferPointer {
            tinylid_detect(detector, $0.baseAddress, $0.count, list, &code, code.count, &probability)
        }
        return found == 1 ? Detection(code: String(cString: code), probability: probability) : nil
    }
}

/// Which language to recognize: one the user picked, or the best match among several.
public struct LanguageChoice {
    public let candidates: [String]
    public let fallback: String

    public var isAutomatic: Bool { candidates.count > 1 }

    public init(candidates: [String], fallback: String) {
        self.candidates = candidates
        self.fallback = fallback
    }

    public init(only code: String) { self.init(candidates: [code], fallback: code) }

    /// How sure detection must be before it is trusted: the less speech it heard, the surer.
    static func requiredProbability(speechSeconds: Double) -> Float {
        switch speechSeconds {
        case ..<2: 0.85
        case ..<5: 0.75
        default: 0.6
        }
    }

    /// Below this, even a last-resort guess is worse than the fallback.
    static let minimumGuess: Float = 0.4
}

public struct Transcript: Equatable {
    public let text: String
    public let code: String
    /// The language was picked by the user or detected with confidence, so it is a good default for next time.
    public let isCertain: Bool
}
