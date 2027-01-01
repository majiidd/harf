import AppKit
import UniformTypeIdentifiers

enum FilePicker {
    private(set) static var isOpen = false

    static func open(for model: AppModel) {
        let panel = NSOpenPanel()
        // Ogg is listed by extension: voice messages from Telegram and WhatsApp use it.
        panel.allowedContentTypes = [.audio, .movie]
            + ["ogg", "oga", "opus"].compactMap { UTType(filenameExtension: $0) }
        isOpen = true
        defer { isOpen = false }
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url { model.transcribe(url) }
    }
}
