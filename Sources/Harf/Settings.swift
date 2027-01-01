import Foundation
import HarfCore

/// User preferences, kept in UserDefaults.
final class Settings: ObservableObject {
    private let defaults: UserDefaults

    @Published var interface: InterfaceLanguage { didSet { defaults.set(interface.rawValue, forKey: "interface") } }
    @Published var shortcut: Shortcut { didSet { defaults.set(shortcut.rawValue, forKey: "shortcut") } }
    @Published var autoCopy: Bool { didSet { defaults.set(autoCopy, forKey: "autoCopy") } }
    @Published var autoPaste: Bool { didSet { defaults.set(autoPaste, forKey: "autoPaste") } }
    /// Base codes of the languages the user speaks.
    @Published var languages: [String] { didSet { defaults.set(languages, forKey: "languages") } }
    /// The written variant chosen for a base language, e.g. `uz: uz-Cyrl`.
    @Published var variants: [String: String] { didSet { defaults.set(variants, forKey: "variants") } }
    /// The one language to recognize, or nil to detect it.
    @Published var fixedLanguage: String? { didSet { defaults.set(fixedLanguage, forKey: "fixedLanguage") } }
    /// The language of the last dictation: the best first guess for the next.
    var lastLanguage: String? { didSet { defaults.set(lastLanguage, forKey: "lastLanguage") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        interface = defaults.string(forKey: "interface").flatMap(InterfaceLanguage.init) ?? .system
        shortcut = defaults.string(forKey: "shortcut").flatMap(Shortcut.init) ?? .controlOptionH
        autoCopy = defaults.object(forKey: "autoCopy") as? Bool ?? true
        autoPaste = defaults.bool(forKey: "autoPaste")
        languages = defaults.stringArray(forKey: "languages") ?? ["fa", "en"]
        variants = defaults.dictionary(forKey: "variants") as? [String: String] ?? [:]
        fixedLanguage = defaults.string(forKey: "fixedLanguage")
        lastLanguage = defaults.string(forKey: "lastLanguage")
    }

    func code(for language: Language) -> String {
        variants[language.base].flatMap { language.variants.contains($0) ? $0 : nil } ?? language.variants[0]
    }
}
