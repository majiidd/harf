import Foundation

/// One downloadable model file and the language codes it can recognize.
public struct ModelFile: Codable, Hashable, Identifiable {
    public let file: String
    public let helper: Bool
    public let languages: [String]
    public let url: URL
    /// Download size in bytes (gzipped).
    public let size: Int64
    public let sha256: String

    public var id: String { file }
}

/// One row of the language list: a base language such as `uz` and its written variants or dialects.
public struct Language: Hashable, Identifiable {
    public let base: String
    /// Full codes as tinyasr names them, default first: `["uz-Latn", "uz-Latin-Russian", "uz-Cyrl"]`.
    public let variants: [String]
    public let model: ModelFile

    public var id: String { base }
}

public struct Catalog {
    public let files: [ModelFile]
    public let languages: [Language]

    public init(files: [ModelFile]) {
        self.files = files
        var order: [String] = []
        var variants: [String: [String]] = [:]
        var models: [String: ModelFile] = [:]
        for file in files where !file.helper {
            for code in file.languages {
                let base = Catalog.base(of: code)
                if models[base] == nil {
                    models[base] = file
                    order.append(base)
                }
                if models[base] == file { variants[base, default: []].append(code) }
            }
        }
        languages = order.map { Language(base: $0, variants: variants[$0]!, model: models[$0]!) }
    }

    public init(contentsOf url: URL) throws {
        self.init(files: try JSONDecoder().decode([ModelFile].self, from: Data(contentsOf: url)))
    }

    public func language(_ base: String) -> Language? {
        languages.first { $0.base == base }
    }

    public func file(named name: String) -> ModelFile? {
        files.first { $0.file == name }
    }

    /// `uz-Cyrl` and `uz_cyrl` are both `uz`.
    public static func base(of code: String) -> String {
        String(code.prefix { $0 != "-" && $0 != "_" }).lowercased()
    }
}
