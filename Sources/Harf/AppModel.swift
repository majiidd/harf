import AppKit
import HarfCore
import ServiceManagement

/// Loudness of the last moments, newest first. Separate from AppModel so that only the bars redraw.
final class LevelMeter: ObservableObject {
    static let count = 12
    @Published private(set) var levels = [Float](repeating: 0, count: LevelMeter.count)

    func add(_ samples: [Float]) {
        guard !samples.isEmpty else { return }
        let power = samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)
        // -50 dB (a quiet room) to -10 dB (close speech) fills the bar.
        let level = min(max((10 * log10(power + 1e-9) + 50) / 40, 0), 1)
        levels = [level] + levels.dropLast()
    }

    func reset() { levels = levels.map { _ in 0 } }
}

/// What the app is doing, and everything the buttons do.
final class AppModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case recording
        /// The accurate pass after a dictation.
        case finishing
        case file(progress: Double)
    }

    enum Page { case main, settings }

    struct Notice: Equatable {
        enum Action { case allowMicrophone, allowPasting }
        let text: InterfaceLanguage.Text
        var isProblem = true
        var action: Action?
    }

    let settings: Settings
    let store: ModelStore
    let meter = LevelMeter()

    @Published private(set) var phase = Phase.idle
    @Published var page = Page.main
    /// The finished text; the user can edit it.
    @Published var text = ""
    /// Words that may still change while recording.
    @Published private(set) var partial = ""
    /// The language of the text on screen.
    @Published private(set) var textCode: String?
    @Published private(set) var seconds = 0
    @Published private(set) var notice: Notice?
    /// Download progress by model file name.
    @Published private(set) var downloads: [String: Double] = [:]
    @Published var languageFilter = ""
    @Published var shortcutIsTaken = false

    /// Called when a dictation was typed into another app, so the popover can get out of the way.
    var onPasted: () -> Void = {}

    private let engine: SpeechEngine
    private let output = TextOutput()
    private let microphone = MicrophoneRecorder()
    private var live: LiveTranscriber?
    private var file: FileTranscriber?
    private var timer: Timer?
    private var noticeTimer: Timer?

    init(store: ModelStore, settings: Settings) {
        self.store = store
        self.settings = settings
        engine = SpeechEngine(store: store)
    }

    var isBusy: Bool { phase != .idle }

    // MARK: Languages

    var spokenLanguages: [Language] { settings.languages.compactMap(store.catalog.language) }

    private var choice: LanguageChoice {
        if let fixed = settings.fixedLanguage.flatMap(store.catalog.language), isInstalled(fixed) {
            return LanguageChoice(only: settings.code(for: fixed))
        }
        let codes = spokenLanguages.filter(isInstalled).map(settings.code)
        let fallback = codes.first { Catalog.base(of: $0) == settings.lastLanguage } ?? codes.first ?? "fa"
        return LanguageChoice(candidates: codes, fallback: fallback)
    }

    func isInstalled(_ language: Language) -> Bool { store.path(of: language.model) != nil }

    func prepare() {
        if !isBusy { engine.prepare(code: choice.fallback) }
    }

    func setSpoken(_ language: Language, _ isOn: Bool) {
        if isOn {
            guard isInstalled(language) else { return download(language) }
            if !settings.languages.contains(language.base) { settings.languages.append(language.base) }
        } else {
            guard settings.languages.count > 1 else { return }  // something must be recognizable
            settings.languages.removeAll { $0 == language.base }
            if settings.fixedLanguage == language.base { settings.fixedLanguage = nil }
            if !spokenLanguages.contains(where: { $0.model == language.model }) {
                store.removeDownload(language.model)
            }
        }
    }

    private func download(_ language: Language) {
        let name = language.model.file
        guard downloads[name] == nil else { return }
        downloads[name] = 0
        store.download(language.model, progress: { [weak self] in self?.downloads[name] = $0 }) { [weak self] result in
            guard let self else { return }
            self.downloads[name] = nil
            switch result {
            case .success: self.setSpoken(language, true)
            case .failure: self.show(Notice(text: .downloadFailed))
            }
        }
    }

    // MARK: Dictation

    func toggleRecording() {
        switch phase {
        case .idle: startRecording()
        case .recording: stopRecording()
        case .finishing, .file: break
        }
    }

    private func startRecording() {
        page = .main
        MicrophoneRecorder.requestAccess { [weak self] granted in
            guard let self, self.phase == .idle else { return }
            guard granted else {
                return self.show(Notice(text: .microphoneDenied, action: .allowMicrophone))
            }
            self.beginRecording()
        }
    }

    private func beginRecording() {
        let choice = self.choice
        let live = LiveTranscriber(engine: engine, choice: choice) { [weak self] update in
            guard let self, self.phase == .recording else { return }
            self.text = update.committed
            self.partial = update.partial
            self.textCode = update.code
        }
        do {
            try microphone.start { [weak self] samples in
                live.push(samples)
                DispatchQueue.main.async { self?.meter.add(samples) }
            }
        } catch {
            live.cancel()
            return show(Notice(text: .noMicrophone))
        }
        self.live = live
        clear()
        phase = .recording
        let start = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            let elapsed = Int(Date().timeIntervalSince(start))
            if self?.seconds != elapsed { self?.seconds = elapsed }
        }
    }

    private func stopRecording() {
        phase = .finishing
        timer?.invalidate()
        // The last word is still on its way through the audio buffers.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [self] in
            microphone.stop()
            meter.reset()
            guard phase == .finishing else { return }  // cancelled meanwhile
            live?.finish { [weak self] result in
                guard let self else { return }
                self.live = nil
                self.finish(result, isDictation: true)
            }
        }
    }

    func cancel() {
        timer?.invalidate()
        microphone.stop()
        meter.reset()
        live?.cancel()
        file?.cancel()
        live = nil
        file = nil
        clear()
        phase = .idle
    }

    // MARK: Files

    func transcribe(_ url: URL) {
        guard !isBusy else { return }
        page = .main
        clear()
        phase = .file(progress: 0)
        let file = FileTranscriber(engine: engine)
        self.file = file
        file.transcribe(url, choice: choice, onUpdate: { [weak self] text, code, progress in
            self?.text = text
            self?.textCode = code
            self?.phase = .file(progress: progress)
        }) { [weak self] result in
            self?.file = nil
            self?.finish(result, isDictation: false)
        }
    }

    // MARK: Results

    private func finish(_ result: Result<Transcript, HarfError>, isDictation: Bool) {
        phase = .idle
        partial = ""
        switch result {
        case .success(let transcript):
            text = transcript.text
            textCode = transcript.code
            guard !text.isEmpty else {
                textCode = nil
                return show(Notice(text: .nothingHeard))
            }
            if isDictation, transcript.isCertain { settings.lastLanguage = Catalog.base(of: transcript.code) }
            deliver(isDictation: isDictation)
        case .failure(let error):
            show(Notice(text: error.message))
        }
    }

    private func deliver(isDictation: Bool) {
        let pastes = isDictation && settings.autoPaste
        guard settings.autoCopy || pastes else { return }
        TextOutput.copy(text)
        guard pastes else { return show(Notice(text: .copied, isProblem: false)) }
        guard TextOutput.canPaste else {
            return show(Notice(text: .accessibilityNeeded, action: .allowPasting))
        }
        show(Notice(text: .typed, isProblem: false))
        onPasted()
        output.paste()
    }

    func copy() {
        guard !text.isEmpty else { return }
        TextOutput.copy(text)
        show(Notice(text: .copied, isProblem: false))
    }

    func clearText() {
        if !isBusy { clear() }
    }

    private func clear() {
        text = ""
        partial = ""
        textCode = nil
        seconds = 0
        notice = nil
    }

    private func show(_ notice: Notice) {
        self.notice = notice
        noticeTimer?.invalidate()
        guard !notice.isProblem else { return }
        noticeTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { [weak self] _ in
            self?.notice = nil
        }
    }

    func perform(_ action: Notice.Action) {
        notice = nil
        switch action {
        case .allowMicrophone:
            let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
            NSWorkspace.shared.open(URL(string: pane)!)
        case .allowPasting:
            TextOutput.openAccessibilitySettings()
        }
    }

    // MARK: Settings

    func setAutoPaste(_ isOn: Bool) {
        settings.autoPaste = isOn
        if isOn, !TextOutput.canPaste { TextOutput.askForPastePermission() }
    }

    var launchesAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    func setLaunchesAtLogin(_ isOn: Bool) {
        objectWillChange.send()
        try? isOn ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
    }

    #if DEBUG
    func fake(phase: Phase, text: String = "", partial: String = "", code: String? = nil, seconds: Int = 0) {
        (self.phase, self.text, self.partial, textCode, self.seconds) = (phase, text, partial, code, seconds)
    }
    func fake(notice: Notice?) { self.notice = notice }
    #endif
}

private extension HarfError {
    var message: InterfaceLanguage.Text {
        switch self {
        case .microphoneDenied: .microphoneDenied
        case .noMicrophone: .noMicrophone
        case .unreadableFile: .unreadableFile
        case .downloadFailed: .downloadFailed
        case .modelMissing, .engine: .engineFailed
        }
    }
}
