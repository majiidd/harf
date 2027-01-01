import AppKit
import SwiftUI

/// The text: selectable always, editable once finished. Words that may still change are dimmed.
struct TranscriptView: NSViewRepresentable {
    @Binding var text: String
    let partial: String
    let isRightToLeft: Bool
    let isEditable: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let view = scroll.documentView as! NSTextView
        view.delegate = context.coordinator
        view.drawsBackground = false
        view.isRichText = false
        view.allowsUndo = true
        view.textContainerInset = NSSize(width: 8, height: 10)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let view = scroll.documentView as! NSTextView
        context.coordinator.parent = self
        view.isEditable = isEditable

        let separator = text.isEmpty || partial.isEmpty || text.last?.isNewline == true ? "" : " "
        let shown = text + separator + partial
        let direction: NSWritingDirection = isRightToLeft ? .rightToLeft : .leftToRight
        guard view.string != shown || context.coordinator.direction != direction else { return }
        context.coordinator.direction = direction

        let paragraph = NSMutableParagraphStyle()
        paragraph.baseWritingDirection = direction
        paragraph.alignment = isRightToLeft ? .right : .left
        paragraph.lineSpacing = 4
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph,
        ]
        let styled = NSMutableAttributedString(string: shown, attributes: attributes)
        let stable = (text as NSString).length
        styled.addAttribute(
            .foregroundColor, value: Coordinator.unsettled,
            range: NSRange(location: stable, length: styled.length - stable)
        )
        view.textStorage?.setAttributedString(styled)
        view.typingAttributes = attributes
        if !isEditable { view.scrollToEndOfDocument(nil) }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: TranscriptView
        var direction: NSWritingDirection?
        /// The system's secondary color is too faint on glass.
        static let unsettled = NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark])
                .map { $0 == .darkAqua || $0 == .vibrantDark } ?? false
            return (isDark ? NSColor.white : .black).withAlphaComponent(0.6)
        }

        init(_ parent: TranscriptView) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard parent.isEditable, let view = notification.object as? NSTextView else { return }
            parent.text = view.string
        }
    }
}
