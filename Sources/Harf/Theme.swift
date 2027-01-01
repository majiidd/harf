import AppKit
import SwiftUI

enum Theme {
    static let size = CGSize(width: 340, height: 400)
    static let cornerRadius: CGFloat = 24

    /// Vibrant Persian turquoise-azure to deep luminous lapis blue.
    static let turquoise = Color(red: 0.03, green: 0.56, blue: 0.96)
    static let lapis = Color(red: 0.08, green: 0.28, blue: 0.90)
    static let gradient = LinearGradient(colors: [turquoise, lapis], startPoint: .topLeading, endPoint: .bottomTrailing)
    /// The same blues for thin shapes drawn straight on the window, brighter in dark mode, where lapis would fade away.
    static let ink = LinearGradient(
        colors: [
            adaptive(light: turquoise, dark: Color(red: 0.30, green: 0.88, blue: 0.96)),
            adaptive(light: lapis, dark: Color(red: 0.48, green: 0.72, blue: 1.0)),
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    private static func adaptive(light: Color, dark: Color) -> Color {
        Color(nsColor: NSColor(name: nil) { NSColor($0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light) })
    }
    static let recordingGlow = Color(red: 0.90, green: 0.12, blue: 0.24)
    static let recording = LinearGradient(
        colors: [Color(red: 1.0, green: 0.29, blue: 0.29), Color(red: 0.84, green: 0.08, blue: 0.24)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    /// Wraps a SwiftUI root view in a genuine translucent glass container (Liquid Glass on macOS 26+).
    static func makeGlassView<Content: View>(rootView: Content) -> NSView {
        let hosting = NSHostingView(rootView: rootView)
        hosting.translatesAutoresizingMaskIntoConstraints = false
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor

        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView(frame: NSRect(origin: .zero, size: size))
            glass.style = .clear
            glass.cornerRadius = cornerRadius
            glass.contentView = hosting
            return glass
        }
        #endif

        let visual = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        visual.material = .hudWindow
        visual.blendingMode = .behindWindow
        visual.state = .active
        visual.wantsLayer = true
        visual.layer?.cornerRadius = cornerRadius
        visual.layer?.masksToBounds = true
        visual.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: visual.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: visual.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: visual.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: visual.bottomAnchor),
        ])
        return visual
    }

    /// The menu bar icon: the letter ح, the first of حرف. macOS colors it to suit the menu bar.
    static let menuBarIcon: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            drawLetter(in: rect, size: 17, color: .black)
        }
        image.isTemplate = true
        return image
    }()

    /// The same letter in white on red. Not a tint of the icon above: macOS draws that black, lost on a dark menu bar.
    static let recordingMenuBarIcon = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { rect in
        NSColor(red: 0.9, green: 0.2, blue: 0.25, alpha: 1).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5).fill()
        return drawLetter(in: rect, size: 14, color: .white)
    }

    private static func drawLetter(in rect: NSRect, size: CGFloat, color: NSColor) -> Bool {
        let font = NSFont.systemFont(ofSize: size, weight: .bold)
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: "ح", attributes: [.font: font, .foregroundColor: color])
        )
        guard let context = NSGraphicsContext.current?.cgContext else { return false }
        let glyph = CTLineGetImageBounds(line, context)
        context.textPosition = CGPoint(x: rect.midX - glyph.midX, y: rect.midY - glyph.midY)
        CTLineDraw(line, context)
        return true
    }
}

/// Floating borderless glass panel anchored below the menu bar icon.
/// Stays glassy even when opened non-activating via the global shortcut.
final class GlassPanel: NSPanel {
    init(contentView: NSView, size: CGSize = Theme.size) {
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        self.contentView = contentView
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Liquid Glass on macOS 26 and later, a translucent material before that.
extension View {
    @ViewBuilder
    func glass(in shape: some InsettableShape) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            material(in: shape)
        }
        #else
        material(in: shape)
        #endif
    }

    /// Clear interactive glass for vivid colored controls so the color stays saturated rather than milky.
    @ViewBuilder
    func clearGlass(in shape: some InsettableShape) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            glassEffect(.clear.interactive(), in: shape)
        } else {
            self
        }
        #else
        self
        #endif
    }

    private func material(in shape: some InsettableShape) -> some View {
        background(.ultraThinMaterial, in: shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.5), .white.opacity(0.14)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.75
                )
            )
    }

    /// Frosted inner glass well for settings cards.
    func pane(cornerRadius: CGFloat) -> some View {
        modifier(GlassPaneModifier(cornerRadius: cornerRadius))
    }

    /// Clean solid surface for the text transcript area (no glass transparency behind text).
    func editorPane(cornerRadius: CGFloat) -> some View {
        modifier(SolidPaneModifier(cornerRadius: cornerRadius))
    }

    /// Subtle specular hairline framing the outer glass panel.
    func glassShellBorder() -> some View {
        modifier(GlassShellBorderModifier())
    }
}

private struct GlassPaneModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let fillTop = scheme == .dark ? Color.white.opacity(0.10) : Color.white.opacity(0.36)
        let fillBottom = scheme == .dark ? Color.white.opacity(0.04) : Color.white.opacity(0.18)
        let strokeTop = scheme == .dark ? Color.white.opacity(0.28) : Color.white.opacity(0.70)
        let strokeBottom = scheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.20)
        content
            .background(
                LinearGradient(colors: [fillTop, fillBottom], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: shape
            )
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [strokeTop, strokeBottom], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.75
                )
            )
    }
}

private struct SolidPaneModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let fill = Color(nsColor: .textBackgroundColor)
        let stroke = scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08)
        content
            .background(fill, in: shape)
            .overlay(shape.strokeBorder(stroke, lineWidth: 0.75))
    }
}

private struct GlassShellBorderModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
        let tint = scheme == .dark ? Color.black.opacity(0.18) : Color.white.opacity(0.16)
        let rimTop = scheme == .dark ? Color.white.opacity(0.34) : Color.white.opacity(0.78)
        let rimBottom = scheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.22)
        content
            .background(tint, in: shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [rimTop, rimBottom], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
            )
    }
}

/// Neighbouring glass must share a container to be drawn as one material.
struct GlassGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            GlassEffectContainer { content }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// A round glass icon button.
struct IconButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 34
    var iconSize: CGFloat = 14
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: iconSize, weight: .medium))
                .frame(width: size, height: size)
                .contentShape(Circle())
                .glass(in: Circle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// A glass pop-up menu for choosing one value.
struct ChoiceMenu<Value: Hashable>: View {
    let label: String
    let values: [Value]
    @Binding var selection: Value
    let title: (Value) -> String

    var body: some View {
        Menu {
            ForEach(values, id: \.self) { value in
                Toggle(title(value), isOn: Binding(get: { selection == value }, set: { _ in selection = value }))
            }
        } label: {
            HStack(spacing: 5) {
                Text(title(selection)).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .semibold))
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 10)
            .frame(height: 24)
            .contentShape(Capsule())
            .glass(in: Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(label)
        .accessibilityValue(title(selection))
    }
}
