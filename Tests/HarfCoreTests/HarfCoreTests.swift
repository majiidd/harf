import AVFoundation
import Foundation
import Testing
@testable import HarfCore

private let root = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

private func catalog() throws -> Catalog {
    try Catalog(contentsOf: root.appendingPathComponent("Resources/catalog.json"))
}

private func temporaryFolder() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("harf-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

/// The models `make setup` downloaded.
private func store() throws -> ModelStore {
    try ModelStore(catalog: catalog(), bundled: root.appendingPathComponent("models"), downloaded: temporaryFolder())
}

private func fixture(_ name: String) -> URL {
    root.appendingPathComponent("Tests/HarfCoreTests/Fixtures/\(name).m4a")
}

private func audio(_ name: String) throws -> [Float] {
    let reader = try AudioFileReader(url: fixture(name))
    var samples: [Float] = []
    while let chunk = try reader.next() { samples += chunk }
    return samples
}

private let both = LanguageChoice(candidates: ["fa", "en"], fallback: "fa")

@Suite struct CatalogTests {
    @Test func groupsVariantsUnderOneLanguage() throws {
        let catalog = try catalog()
        #expect(catalog.language("uz")?.variants == ["uz-Latn", "uz-Latin-Russian", "uz-Cyrl"])
        #expect(catalog.language("no")?.variants == ["no-Bokmål", "no-Nynorsk"])
        #expect(catalog.language("fa")?.model.file == "fa.tzf")
        #expect(catalog.language("en")?.model == catalog.language("ru")?.model)
        #expect(Set(catalog.languages.map(\.base)).count == catalog.languages.count)
    }

    @Test func helpersAreNotLanguages() throws {
        let catalog = try catalog()
        #expect(catalog.language("tinylid") == nil)
        #expect(catalog.language("silero") == nil)
        #expect(catalog.file(named: "tinylid.bin")?.helper == true)
    }

    @Test func downloadsArePinned() throws {
        for file in try catalog().files {
            #expect(!file.url.path.contains("/resolve/main/"))
            #expect(file.sha256.count == 64)
        }
    }
}

@Suite struct WordsTests {
    private func words(_ json: String) throws -> [Word] { try JSONDecoder().decode([Word].self, from: Data(json.utf8)) }

    @Test func spacesAndJoins() throws {
        var text = ""
        Words.append(try words(#"[{"text":"Hello"},{"text":",","join":true},{"text":"world"}]"#), to: &text)
        Words.append(try words(#"[{"text":"\n\n","join":true},{"text":"Next"}]"#), to: &text)
        #expect(text == "Hello, world\n\nNext")
    }
}

@Suite struct ModelStoreTests {
    private func gzip(_ data: Data, in folder: URL) throws -> URL {
        let plain = folder.appendingPathComponent("plain")
        try data.write(to: plain)
        let process = try Process.run(URL(fileURLWithPath: "/usr/bin/gzip"), arguments: [plain.path])
        process.waitUntilExit()
        return plain.appendingPathExtension("gz")
    }

    private func file(sha256: String) -> ModelFile {
        ModelFile(
            file: "xx.tzf", helper: false, languages: ["xx"], url: URL(string: "https://example.com/xx.tzf.gz")!,
            size: 1, sha256: sha256
        )
    }

    @Test func installsAndRemovesADownload() throws {
        let folder = try temporaryFolder()
        let content = Data("a model".utf8)
        let archive = try gzip(content, in: folder)
        let file = file(sha256: try ModelStore.sha256(of: archive))
        let store = ModelStore(
            catalog: Catalog(files: [file]), bundled: folder, downloaded: folder.appendingPathComponent("downloads")
        )
        #expect(store.path(of: file) == nil)
        try store.install(gzip: archive, as: file)
        let path = try #require(store.path(of: file))
        #expect(FileManager.default.contents(atPath: path) == content)
        store.removeDownload(file)
        #expect(store.path(of: file) == nil)
    }

    @Test func refusesAWrongChecksum() throws {
        let folder = try temporaryFolder()
        let archive = try gzip(Data("tampered".utf8), in: folder)
        let file = file(sha256: String(repeating: "0", count: 64))
        let store = ModelStore(catalog: Catalog(files: [file]), bundled: folder, downloaded: folder)
        #expect(throws: HarfError.downloadFailed) { try store.install(gzip: archive, as: file) }
        #expect(store.path(of: file) == nil)
    }
}

/// These run the real models on real recordings.
@Suite struct RecognitionTests {
    private func transcribe(_ url: URL, _ choice: LanguageChoice) async throws -> Transcript {
        let transcriber = FileTranscriber(engine: SpeechEngine(store: try store()))
        return try await withCheckedThrowingContinuation { done in
            transcriber.transcribe(url, choice: choice, onUpdate: { _, _, _ in }) { done.resume(with: $0) }
        }
    }

    /// Plays a recording into live dictation in microphone-sized pieces. Waits for the engine after each one: on a
    /// slow machine they would pile up, and when the language is checked would depend on the machine's speed.
    private func dictate(_ samples: [Float], _ choice: LanguageChoice) async throws -> (Transcript, [LiveTranscriber.Update]) {
        var updates: [LiveTranscriber.Update] = []
        let engine = SpeechEngine(store: try store())
        let live = LiveTranscriber(engine: engine, choice: choice) { updates.append($0) }
        for start in stride(from: 0, to: samples.count, by: 1600) {
            live.push(Array(samples[start..<min(start + 1600, samples.count)]))
            await withCheckedContinuation { done in engine.queue.async { done.resume() } }
        }
        let transcript = try await withCheckedThrowingContinuation { done in live.finish { done.resume(with: $0) } }
        return (transcript, updates)
    }

    @Test func persianFile() async throws {
        let transcript = try await transcribe(fixture("fa"), both)
        #expect(transcript.code == "fa")
        #expect(transcript.isCertain)
        #expect(transcript.text.contains("همه را تحت تاثیر قرار داد"))
        #expect(transcript.text.contains("افراد عادی"))
    }

    @Test func englishFile() async throws {
        let transcript = try await transcribe(fixture("en"), both)
        #expect(transcript.code == "en")
        #expect(transcript.text.lowercased().contains("thousands of miles away"))
    }

    @Test func liveDictationSwitchesToTheSpokenLanguage() async throws {
        let (transcript, updates) = try await dictate(audio("en"), both)
        #expect(updates.first?.code == "fa")
        #expect(updates.last?.code == "en")
        #expect(transcript.code == "en")
        #expect(transcript.isCertain)
        #expect(transcript.text.lowercased().contains("using a satellite"))
    }

    @Test func liveDictationShowsTextWhileSpeaking() async throws {
        let (transcript, updates) = try await dictate(audio("fa"), LanguageChoice(only: "fa"))
        #expect(updates.contains { !($0.committed + $0.partial).isEmpty })
        #expect(transcript.text.contains("افراد عادی"))
    }

    @Test func silenceIsNoText() async throws {
        let (transcript, _) = try await dictate([Float](repeating: 0, count: 48_000), both)
        #expect(transcript.text.isEmpty)
        #expect(!transcript.isCertain)
    }

    @Test func noAudioAtAll() async throws {
        let (transcript, _) = try await dictate([], both)
        #expect(transcript.text.isEmpty)
    }

    @Test func notAnAudioFile() async throws {
        await #expect(throws: HarfError.unreadableFile) {
            _ = try await transcribe(root.appendingPathComponent("Package.swift"), both)
        }
    }

    @Test func languageWithoutAModel() async throws {
        await #expect(throws: HarfError.modelMissing("fr-de.tzf")) {
            _ = try await dictate(audio("en"), LanguageChoice(only: "de"))
        }
    }

    /// What a microphone delivers: small 48 kHz stereo buffers.
    @Test func microphoneBuffers() async throws {
        let source = try AVAudioFile(forReading: fixture("en"))
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        let whole = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: AVAudioFrameCount(source.length))!
        try source.read(into: whole)
        let converter = AVAudioConverter(from: source.processingFormat, to: format)!
        let upsampled = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: whole.frameLength * 4)!
        var given = false
        converter.convert(to: upsampled, error: nil) { _, status in
            status.pointee = given ? .endOfStream : .haveData
            defer { given = true }
            return given ? nil : whole
        }

        let resampler = try #require(Resampler(from: format))
        var samples: [Float] = []
        for start in stride(from: 0, to: Int(upsampled.frameLength), by: 2048) {
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2048)!
            buffer.frameLength = AVAudioFrameCount(min(2048, Int(upsampled.frameLength) - start))
            for channel in 0..<2 {
                buffer.floatChannelData![channel].update(
                    from: upsampled.floatChannelData![channel] + start, count: Int(buffer.frameLength)
                )
            }
            samples += resampler.convert(buffer)
        }
        #expect(abs(samples.count - Int(upsampled.frameLength) / 3) < 400)
        let (transcript, _) = try await dictate(samples, both)
        #expect(transcript.text.lowercased().contains("thousands of miles away"))
    }

    /// Downloads a real model (35 MB), so it only runs when asked: HARF_NETWORK_TESTS=1 make test
    @Test(.enabled(if: ProcessInfo.processInfo.environment["HARF_NETWORK_TESTS"] != nil))
    func downloadedLanguage() async throws {
        let store = try store()
        let german = try #require(store.catalog.language("de"))
        #expect(store.path(of: german.model) == nil)
        var progress: [Double] = []
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            store.download(german.model, progress: { progress.append($0) }) { done.resume(with: $0) }
        }
        #expect(progress.last == 1)
        let (transcript, _) = try await dictateSilence(SpeechEngine(store: store), code: "de")
        #expect(transcript.text.isEmpty)
        store.removeDownload(german.model)
        #expect(store.path(of: german.model) == nil)
    }

    private func dictateSilence(_ engine: SpeechEngine, code: String) async throws -> (Transcript, LiveTranscriber) {
        let live = LiveTranscriber(engine: engine, choice: LanguageChoice(only: code)) { _ in }
        live.push([Float](repeating: 0, count: 16_000))
        return (try await withCheckedThrowingContinuation { done in live.finish { done.resume(with: $0) } }, live)
    }
}
