import Foundation
import HarfCore

/// `Harf --transcribe <file> [--lang <code>]` prints the text of a file, without the GUI.
enum CommandLineTool {
    static func run(_ arguments: [String]) -> Bool {
        guard let index = arguments.firstIndex(where: { $0 == "--transcribe" }) else { return false }
        func value(after flag: String) -> String? {
            arguments.firstIndex(of: flag).flatMap { $0 + 1 < arguments.count ? arguments[$0 + 1] : nil }
        }
        guard index + 1 < arguments.count else { fail("usage: Harf --transcribe <file> [--lang <code>]") }
        let url = URL(fileURLWithPath: arguments[index + 1])
        do {
            let store = try ModelStore.standard(resources: Bundle.main.resourceURL!)
            let installed = store.catalog.languages.filter { store.path(of: $0.model) != nil }
            let choice: LanguageChoice
            if let code = value(after: "--lang") {
                guard installed.contains(where: { $0.base == Catalog.base(of: code) }) else {
                    fail("language not installed: \(code)")
                }
                choice = LanguageChoice(only: code)
            } else {
                let codes = installed.map { $0.variants[0] }
                choice = LanguageChoice(candidates: codes, fallback: codes.contains("fa") ? "fa" : codes[0])
            }
            let transcriber = FileTranscriber(engine: SpeechEngine(store: store))
            transcriber.transcribe(url, choice: choice, onUpdate: { _, _, _ in }) { result in
                switch result {
                case .success(let transcript):
                    FileHandle.standardError.write(Data("language: \(transcript.code)\n".utf8))
                    print(transcript.text)
                    exit(0)
                case .failure(let error): fail("\(error)")
                }
            }
            RunLoop.main.run()
        } catch { fail("\(error)") }
        return true
    }

    private static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(1)
    }
}
