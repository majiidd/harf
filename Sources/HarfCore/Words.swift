import Foundation

/// A recognized word as tinyasr reports it.
struct Word: Decodable {
    let text: String
    /// Attach to the previous word without a space (also set on line breaks).
    let join: Bool?
}

enum Words {
    static func append(_ words: [Word], to text: inout String) {
        for word in words {
            let needsSpace = !text.isEmpty && word.join != true && text.last?.isNewline != true
            text += needsSpace ? " " + word.text : word.text
        }
    }

    static func decode<T: Decodable>(_ type: T.Type, _ json: UnsafePointer<CChar>?) -> T? {
        guard let json else { return nil }
        return try? JSONDecoder().decode(type, from: Data(bytes: json, count: strlen(json)))
    }
}

/// An event of a live session.
struct LiveEvent: Decodable {
    let type: String
    let words: [Word]?
    let open: [Word]?
    let tail: [Word]?
}
