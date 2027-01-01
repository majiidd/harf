#if DEBUG
import AppKit
import HarfCore
import SwiftUI

/// `Harf --snapshots <folder> [screen …]` draws every screen, or the named ones, to PNG, for the README and for checking layouts.
enum Snapshots {
    static func run(_ arguments: [String]) -> Bool {
        guard let index = arguments.firstIndex(of: "--snapshots"), index + 1 < arguments.count else { return false }
        let folder = URL(fileURLWithPath: arguments[index + 1])
        let only = arguments.dropFirst(index + 2)
        _ = NSApplication.shared
        for interface in InterfaceLanguage.allCases {
            for dark in [false, true] {
                let defaults = UserDefaults(suiteName: "harf.snapshots")!
                defaults.removePersistentDomain(forName: "harf.snapshots")
                let settings = Settings(defaults: defaults)
                settings.interface = interface
                let model = AppModel(store: try! .standard(resources: Bundle.main.resourceURL!), settings: settings)
                let persian = "سلام! این متن را حرف نوشته است. صدای شما هرگز از مک خارج نمی‌شود."
                let english = "Hello! Harf wrote this. Your voice never leaves your Mac."
                let (code, sample) = interface == .persian ? ("fa", persian) : ("en", english)
                func save(_ name: String, scrolledTo offset: CGFloat = 0) {
                    guard only.isEmpty || only.contains(name) else { return }
                    let file = "\(name)-\(interface.rawValue)\(dark ? "-dark" : "").png"
                    draw(model, settings, dark: dark, scrolledTo: offset, to: folder.appendingPathComponent(file))
                }
                save("empty")
                for level in [0.1, 0.5, 0.9, 0.6, 0.3, 0.7, 1, 0.4, 0.2, 0.5, 0.8, 0.5] {
                    model.meter.add([Float(pow(10, (level * 40 - 50) / 20))])
                }
                model.fake(phase: .recording, text: sample, partial: interface == .persian ? "و حالا" : "And now", code: code, seconds: 7)
                save("recording")
                model.fake(phase: .recording, text: "", code: code, seconds: 1)
                save("listening")
                model.fake(phase: .file(progress: 0.6), text: sample, code: code)
                save("file")
                model.fake(phase: .idle, text: interface == .persian ? english : persian, code: interface == .persian ? "en" : "fa")
                save("other-script")
                model.fake(phase: .idle, text: sample, code: code)
                model.fake(notice: .init(text: .copied, isProblem: false))
                save("done")
                model.fake(notice: .init(text: .accessibilityNeeded, action: .allowPasting))
                save("problem")
                model.fake(notice: nil)
                settings.languages = ["fa", "en", "uz", "ar"]
                model.page = .settings
                save("settings")
                save("languages", scrolledTo: 330)
            }
        }
        return true
    }

    /// Glass only exists on screen, so this opens the real glass panel over a backdrop and photographs that.
    private static func draw(_ model: AppModel, _ settings: Settings, dark: Bool, scrolledTo offset: CGFloat, to url: URL) {
        let screen = NSScreen.screens[0].frame
        let size = CGSize(width: Theme.size.width + 60, height: Theme.size.height + 60)
        let frame = CGRect(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2, width: size.width, height: size.height)
        let backdrop = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        backdrop.isReleasedWhenClosed = false
        backdrop.level = .floating
        backdrop.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        backdrop.contentView = NSHostingView(rootView: Backdrop(dark: dark))
        backdrop.orderFrontRegardless()

        let content = Theme.makeGlassView(rootView: RootView(model: model, settings: settings))
        let panel = GlassPanel(contentView: content, size: Theme.size)
        panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let panelOrigin = CGPoint(
            x: frame.midX - Theme.size.width / 2,
            y: frame.midY - Theme.size.height / 2
        )
        panel.setFrame(NSRect(origin: panelOrigin, size: Theme.size), display: true)
        panel.orderFrontRegardless()
        if offset > 0 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            scrollView(in: content)?.documentView?.scroll(CGPoint(x: 0, y: offset))
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))

        let windows = [panel, backdrop].map { CGWindowID($0.windowNumber) }
        let image = photograph(windows)!
        try! NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: url)
        panel.close()
        backdrop.close()
    }

    private static func scrollView(in view: NSView) -> NSScrollView? {
        view as? NSScrollView ?? view.subviews.lazy.compactMap(scrollView).first
    }

    /// An app may photograph its own windows without the Screen Recording permission, but only through this older
    /// call, which newer SDKs no longer declare.
    private static func photograph(_ windows: [CGWindowID]) -> CGImage? {
        typealias Create = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImageFromArray") else {
            return nil
        }
        var ids = windows.map { UnsafeRawPointer(bitPattern: UInt($0)) }
        let list = CFArrayCreate(nil, &ids, ids.count, nil)!
        let ignoreShadows: UInt32 = 1
        return unsafeBitCast(symbol, to: Create.self)(.null, list, ignoreShadows)?.takeRetainedValue()
    }

    private struct Backdrop: View {
        let dark: Bool

        var body: some View {
            LinearGradient(
                colors: dark ? [.indigo, .black, .teal] : [.cyan, .white, .orange, .pink],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        }
    }
}
#endif
