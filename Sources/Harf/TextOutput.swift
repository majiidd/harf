import AppKit
import Carbon.HIToolbox

/// Gets text out of Harf: to the clipboard, and into the app the user was working in.
final class TextOutput {
    private var lastApp: NSRunningApplication?
    private var observer: NSObjectProtocol?

    init() {
        remember(NSWorkspace.shared.frontmostApplication)
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            self?.remember(note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
        }
    }

    private func remember(_ app: NSRunningApplication?) {
        if let app, app != .current { lastApp = app }
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private static var didPromptForAccessibility = false

    static var canPaste: Bool { AXIsProcessTrusted() }

    /// Prompts once per session so Harf registers in System Settings without nagging on every toggle.
    static func askForPastePermission() {
        guard !canPaste else { return }
        let shouldPrompt = !didPromptForAccessibility
        didPromptForAccessibility = true
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: shouldPrompt] as CFDictionary)
    }

    /// Registers Harf in the Accessibility list (if needed) and opens the Privacy → Accessibility pane directly.
    static func openAccessibilitySettings() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false] as CFDictionary)
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        if let url = URL(string: pane) { NSWorkspace.shared.open(url) }
    }

    /// Presses ⌘V in the app that was active before Harf. The text must already be on the clipboard.
    func paste() {
        if NSApp.isActive { lastApp?.activate() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            let source = CGEventSource(stateID: .combinedSessionState)
            for isDown in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: isDown)
                event?.flags = .maskCommand
                event?.post(tap: .cghidEventTap)
            }
        }
    }
}
