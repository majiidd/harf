import CTinyASR
import Foundation

/// Live dictation: text while speaking, then an accurate pass over the whole recording.
public final class LiveTranscriber {
    public struct Update: Equatable {
        /// Words that will not change any more, until the final pass.
        public var committed = ""
        /// Words that may still change.
        public var partial = ""
        public var code: String
    }

    private let engine: SpeechEngine
    private let choice: LanguageChoice
    private let onUpdate: (Update) -> Void

    private let lock = NSLock()
    private var pending: [Float] = []
    private var cancelled = false

    // Used on engine.queue only.
    private var audio: [Float] = []
    private var session: Session?
    private var current: Update
    private var isCertain = false
    private var checkpoints: ArraySlice<Double> = [1, 2, 5, 10, 20]
    private var nextCheck = SpeechEngine.sampleRate
    private var failure: HarfError?

    /// `onUpdate` is called on the main queue.
    public init(engine: SpeechEngine, choice: LanguageChoice, onUpdate: @escaping (Update) -> Void) {
        self.engine = engine
        self.choice = choice
        self.onUpdate = onUpdate
        current = Update(code: choice.fallback)
        engine.queue.async { engine.cancelUnload() }
    }

    /// Adds 16 kHz mono audio, from any thread. Audio that arrives while the engine is busy is processed in one go.
    public func push(_ samples: [Float]) {
        lock.withLock { pending += samples }
        engine.queue.async { self.drain() }
    }

    public func cancel() {
        lock.withLock { cancelled = true }
        engine.queue.async { self.session = nil; self.engine.scheduleUnload() }
    }

    /// Ends the recording. `completion` gets the final text on the main queue.
    public func finish(completion: @escaping (Result<Transcript, HarfError>) -> Void) {
        engine.queue.async { [self] in
            drain()
            session = nil
            defer { engine.scheduleUnload() }
            let result = Result { () throws -> Transcript in
                if let failure { throw failure }
                return try finalPass()
            }.mapError { $0 as? HarfError ?? .engine("\($0)") }
            DispatchQueue.main.async { if !self.isCancelled { completion(result) } }
        }
    }

    private var isCancelled: Bool { lock.withLock { cancelled } }

    private func drain() {
        let samples = lock.withLock { () -> [Float] in
            defer { pending = [] }
            return cancelled ? [] : pending
        }
        guard !samples.isEmpty, failure == nil else { return }
        audio += samples
        do {
            if session == nil { try startSession(code: current.code) } else { handle(session!.push(samples)) }
            try checkLanguage()
        } catch {
            failure = error as? HarfError ?? .engine("\(error)")
        }
    }

    /// Starts in a language from the beginning of the recording, replacing any text so far.
    private func startSession(code: String) throws {
        let session = try Session(model: engine.model(for: code), code: code)
        self.session = session
        current = Update(code: code)
        handle(session.push(audio))
        publish()
    }

    private func handle(_ events: [LiveEvent]) {
        guard !events.isEmpty else { return }
        for event in events {
            switch event.type {
            case "commit":
                Words.append(event.words ?? [], to: &current.committed)
                current.partial = ""
            case "replace":
                current.committed = ""
                Words.append(event.words ?? [], to: &current.committed)
            case "partial":
                current.partial = ""
                Words.append((event.open ?? []) + (event.tail ?? []), to: &current.partial)
            default:
                break
            }
        }
        publish()
    }

    private func publish() {
        let update = current
        DispatchQueue.main.async { if !self.isCancelled { self.onUpdate(update) } }
    }

    /// Listens for the language again after 1, 2, 5, 10 and 20 seconds of speech: later answers are better.
    private func checkLanguage() throws {
        guard choice.isAutomatic, let checkpoint = checkpoints.first, audio.count >= nextCheck else { return }
        nextCheck = audio.count + SpeechEngine.sampleRate / 2
        let recent = audio.prefix(30 * SpeechEngine.sampleRate)
        let seconds = try engine.speechSeconds(in: recent)
        guard seconds >= checkpoint else { return }
        checkpoints = checkpoints.drop { $0 <= seconds }
        guard let best = try engine.detect(recent, candidates: choice.candidates),
              best.probability >= LanguageChoice.requiredProbability(speechSeconds: seconds) else { return }
        isCertain = true
        if best.code != current.code { try startSession(code: best.code) }
    }

    private func finalPass() throws -> Transcript {
        var (code, certain) = (current.code, isCertain || !choice.isAutomatic)
        if choice.isAutomatic, !audio.isEmpty {
            let final = try engine.decideLanguage(audio.prefix(60 * SpeechEngine.sampleRate)[...], choice: choice)
            // A confident answer during the recording beats an unsure one at the end.
            if final.certain || !isCertain { (code, certain) = final }
        }
        guard !audio.isEmpty else { return Transcript(text: "", code: code, isCertain: false) }
        let pass = try FullPass(model: engine.model(for: code), code: code)
        var text = ""
        Words.append(pass.push(audio), to: &text)
        Words.append(pass.finish(), to: &text)
        return Transcript(text: text, code: code, isCertain: certain && !text.isEmpty)
    }
}

/// Swift wrapper of `tinyasr_session`.
private final class Session {
    private let model: LoadedModel
    private let session: OpaquePointer

    init(model: LoadedModel, code: String) throws {
        var message = [CChar](repeating: 0, count: 512)
        guard let session = tinyasr_session_new(model.pointer, code, nil, 0, 0, &message, message.count) else {
            throw HarfError.engine(String(cString: message))
        }
        self.model = model
        self.session = session
    }

    deinit { tinyasr_session_free(session) }

    func push(_ audio: [Float]) -> [LiveEvent] {
        Words.decode([LiveEvent].self, tinyasr_session_push(session, audio, audio.count)) ?? []
    }
}
