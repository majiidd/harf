import AppKit
import SwiftUI

enum Theme {
    static let size = CGSize(width: 340, height: 400)
    /// Turquoise to lapis, the blues of Persian tiles.
    static let turquoise = Color(red: 0.07, green: 0.68, blue: 0.67)
    static let lapis = Color(red: 0.13, green: 0.33, blue: 0.75)
    static let gradient = LinearGradient(colors: [turquoise, lapis], startPoint: .topLeading, endPoint: .bottomTrailing)
    /// The same blues for thin shapes drawn straight on the window, brighter in dark mode, where lapis would fade away.
    static let ink = LinearGradient(
        colors: [
            adaptive(light: turquoise, dark: Color(red: 0.3, green: 0.88, blue: 0.85)),
            adaptive(light: lapis, dark: Color(red: 0.5, green: 0.74, blue: 1)),
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    private static func adaptive(light: Color, dark: Color) -> Color {
        Color(nsColor: NSColor(name: nil) { NSColor($0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light) })
    }
    static let recording = LinearGradient(
        colors: [Color(red: 1, green: 0.42, blue: 0.38), Color(red: 0.86, green: 0.15, blue: 0.27)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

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

/// Liquid Glass on macOS 26 and later, a translucent material before that.
extension View {
    @ViewBuilder
    func glass(in shape: some InsettableShape) -> some View {
        #if compiler(>=6.2)  // the SDK that introduced glass
        if #available(macOS 26, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            material(in: shape)
        }
        #else
        material(in: shape)
        #endif
    }

    private func material(in shape: some InsettableShape) -> some View {
        background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
    }

    /// The pane behind text and settings: clear enough to let the popover's glass through, without being glass on glass.
    func pane(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background(.primary.opacity(0.05), in: shape)
            .overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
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
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 34, height: 34)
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
