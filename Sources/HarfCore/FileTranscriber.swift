import CTinyASR
import Foundation

/// The accurate, full-context pass over audio that is already recorded.
public final class FileTranscriber {
    private let engine: SpeechEngine
    private let lock = NSLock()
    private var cancelled = false

    public init(engine: SpeechEngine) {
        self.engine = engine
    }

    public func cancel() { lock.withLock { cancelled = true } }
    private var isCancelled: Bool { lock.withLock { cancelled } }

    /// Transcribes an audio or video file. `onUpdate` gets the text so far; callbacks arrive on the main queue,
    /// and none after `cancel()`.
    public func transcribe(
        _ url: URL, choice: LanguageChoice,
        onUpdate: @escaping (_ text: String, _ code: String, _ progress: Double) -> Void,
        completion: @escaping (Result<Transcript, HarfError>) -> Void
    ) {
        engine.queue.async { [self] in
            engine.cancelUnload()
            defer { engine.scheduleUnload() }
            let result = Result { try run(url, choice: choice, onUpdate: onUpdate) }
                .mapError { $0 as? HarfError ?? .unreadableFile }
            DispatchQueue.main.async { if !self.isCancelled { completion(result) } }
        }
    }

    private func run(
        _ url: URL, choice: LanguageChoice, onUpdate: @escaping (String, String, Double) -> Void
    ) throws -> Transcript {
        let reader = try AudioFileReader(url: url)
        // A minute from the start is enough to hear the language.
        var head: [Float] = []
        while head.count < 60 * SpeechEngine.sampleRate, let chunk = try reader.next() { head += chunk }
        let (code, certain) = try engine.decideLanguage(head[...], choice: choice)

        var text = ""
        let pass = try FullPass(model: engine.model(for: code), code: code)
        var position = 0
        func push(_ chunk: [Float]) {
            position += chunk.count
            let words = pass.push(chunk)
            guard !words.isEmpty else { return }
            Words.append(words, to: &text)
            let snapshot = text
            let progress = min(1, Double(position) / Double(SpeechEngine.sampleRate) / max(reader.duration, 0.1))
            DispatchQueue.main.async { if !self.isCancelled { onUpdate(snapshot, code, progress) } }
        }
        let step = 10 * SpeechEngine.sampleRate
        for start in stride(from: 0, to: head.count, by: step) where !isCancelled {
            push(Array(head[start..<min(start + step, head.count)]))
        }
        while !isCancelled, let chunk = try reader.next() { push(chunk) }
        Words.append(pass.finish(), to: &text)
        return Transcript(text: text, code: code, isCertain: certain)
    }
}

extension SpeechEngine {
    /// The language of finished audio, and whether that is more than a guess.
    func decideLanguage(_ audio: ArraySlice<Float>, choice: LanguageChoice) throws -> (code: String, certain: Bool) {
        guard choice.isAutomatic else { return (choice.fallback, true) }
        guard let best = try detect(audio, candidates: choice.candidates),
              best.probability >= LanguageChoice.minimumGuess else { return (choice.fallback, false) }
        let seconds = try speechSeconds(in: audio.prefix(30 * SpeechEngine.sampleRate))
        return (best.code, best.probability >= LanguageChoice.requiredProbability(speechSeconds: seconds))
    }
}

/// Swift wrapper of `tinyasr_file`.
final class FullPass {
    private let model: LoadedModel
    private let file: OpaquePointer

    init(model: LoadedModel, code: String) throws {
        var message = [CChar](repeating: 0, count: 512)
        guard let file = tinyasr_file_new(model.pointer, code, 0, &message, message.count) else {
            throw HarfError.engine(String(cString: message))
        }
        self.model = model
        self.file = file
    }

    deinit { tinyasr_file_free(file) }

    func push(_ audio: [Float]) -> [Word] {
        tinyasr_file_push(file, audio, audio.count)
        return drain()
    }

    func finish() -> [Word] {
        tinyasr_file_finish(file)
        return drain()
    }

    private func drain() -> [Word] {
        var words: [Word] = []
        while let json = tinyasr_file_next(file) { words += Words.decode([Word].self, json) ?? [] }
        return words
    }
}
