import HarfCore
import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: Settings

    var body: some View {
        Group {
            switch model.page {
            case .main: MainView(model: model, settings: settings)
            case .settings: SettingsView(model: model, settings: settings)
            }
        }
        .frame(width: Theme.size.width, height: Theme.size.height)
        .glassShellBorder()
        .environment(\.layoutDirection, settings.interface.isRightToLeft ? .rightToLeft : .leftToRight)
        .environment(\.locale, settings.interface.locale)
        .tint(Theme.turquoise)
    }
}

struct MainView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: Settings

    private var t: InterfaceLanguage { settings.interface }

    var body: some View {
        VStack(spacing: 12) {
            GlassGroup {
                HStack {
                    languageMenu
                    Spacer()
                    IconButton(symbol: "gearshape", label: t(.settings)) { model.page = .settings }
                }
            }
            transcript
            notice
            GlassGroup { controls }
        }
        .padding(14)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            _ = providers.first?.loadObject(ofClass: URL.self) { url, _ in
                if let url { DispatchQueue.main.async { model.transcribe(url) } }
            }
            return !model.isBusy
        }
    }

    // MARK: Language

    private var languageMenu: some View {
        Menu {
            Toggle(t(.autoDetect), isOn: selection(nil))
            Divider()
            ForEach(model.spokenLanguages) { language in
                Toggle(language.name(in: t, code: settings.code(for: language)), isOn: selection(language.base))
            }
            Divider()
            Button(t(.moreLanguages)) { model.page = .settings }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: settings.fixedLanguage == nil ? "sparkles" : "globe")
                Text(languageTitle)
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12)
            .frame(height: 34)
            .contentShape(Capsule())
            .glass(in: Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(model.isBusy)
    }

    private func selection(_ base: String?) -> Binding<Bool> {
        Binding(get: { settings.fixedLanguage == base }, set: { _ in settings.fixedLanguage = base })
    }

    private var languageTitle: String {
        func name(_ base: String) -> String {
            guard let language = model.store.catalog.language(base) else { return base }
            return language.name(in: t, code: settings.code(for: language))
        }
        if let fixed = settings.fixedLanguage { return name(fixed) }
        guard let code = model.textCode, !(model.text + model.partial).isEmpty else { return t(.autoDetect) }
        return name(Catalog.base(of: code))
    }

    // MARK: Text

    private var isRightToLeft: Bool {
        guard let code = model.textCode else { return t.isRightToLeft }
        // ku-Sorani and ku-Kurmanji differ in script, but not in a way the system knows.
        if code.lowercased() == "ku-sorani" { return true }
        if code.lowercased() == "ku-kurmanji" { return false }
        return Locale.Language(identifier: Catalog.base(of: code)).characterDirection == .rightToLeft
    }

    private var transcript: some View {
        let canClear = !model.text.isEmpty && !model.isBusy
        return ZStack {
            if model.text.isEmpty, model.partial.isEmpty, model.phase != .idle || model.textCode == nil {
                emptyState
            } else {
                TranscriptView(
                    text: $model.text, partial: model.partial, isRightToLeft: isRightToLeft,
                    isEditable: !model.isBusy, hasFloatingAction: canClear
                )
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .editorPane(cornerRadius: 18)
        .overlay(alignment: .bottomTrailing) {
            if canClear {
                IconButton(symbol: "eraser", label: t(.clear), size: 28, iconSize: 12, action: model.clearText)
                    .padding(8)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.16), value: canClear)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Text("ح")
                .font(.system(size: 54, weight: .bold))
                .foregroundStyle(Theme.ink)
                .accessibilityHidden(true)
            switch model.phase {
            case .recording: Text(t(.listening)).foregroundStyle(.secondary)
            case .finishing, .file: Text(t(.transcribing)).foregroundStyle(.secondary)
            case .idle:
                Text(t(.startHint)).fontWeight(.medium)
                Text(t(.dropHint)).font(.system(size: 11)).foregroundStyle(.secondary)
                if let symbols = settings.shortcut.symbols {
                    Text(symbols)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
                        .environment(\.layoutDirection, .leftToRight)
                        .padding(.top, 2)
                }
            }
        }
        .font(.system(size: 13))
        .multilineTextAlignment(.center)
        .padding()
    }

    private var notice: some View {
        Group {
            if let notice = model.notice {
                HStack(spacing: 6) {
                    Image(systemName: notice.isProblem ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(notice.isProblem ? Color.orange : Theme.turquoise)
                    Text(t(notice.text))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if let action = notice.action {
                        Button(t(.openSystemSettings)) { model.perform(action) }.buttonStyle(.link)
                    }
                }
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.92), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
            }
        }
    }

    // MARK: Controls

    private var controls: some View {
        HStack(spacing: 10) {
            if model.isBusy {
                IconButton(symbol: "xmark", label: t(.cancel), action: model.cancel)
            } else {
                IconButton(symbol: "folder", label: t(.openFile)) { FilePicker.open(for: model) }
            }
            LevelBars(meter: model.meter, isVisible: model.phase == .recording, newestAtTrailing: true)
            RecordButton(model: model, label: t(model.phase == .recording ? .stop : .record))
            LevelBars(meter: model.meter, isVisible: model.phase == .recording, newestAtTrailing: false)
            if model.phase == .recording {
                Text(t.duration(model.seconds))
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 34)
            } else {
                IconButton(
                    symbol: model.notice?.isProblem == false ? "checkmark" : "doc.on.doc", label: t(.copy),
                    action: model.copy
                )
                .disabled(model.text.isEmpty || model.isBusy)
                .opacity(model.text.isEmpty ? 0.4 : 1)
            }
        }
    }
}

private struct RecordButton: View {
    @ObservedObject var model: AppModel
    let label: String

    /// Light catching the edge of the glass.
    private var rim: LinearGradient {
        LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0.14)], startPoint: .top, endPoint: .bottom)
    }

    /// Subtle upper sheen so the vivid button reads like polished glass without washing out the color.
    private var sheen: LinearGradient {
        LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .center)
    }

    var body: some View {
        let isRecording = model.phase == .recording
        Button(action: model.toggleRecording) {
            ZStack {
                switch model.phase {
                case .idle: Image(systemName: "mic.fill").font(.system(size: 22, weight: .semibold))
                case .recording: RoundedRectangle(cornerRadius: 5).frame(width: 18, height: 18)
                case .finishing: ProgressView().controlSize(.small).colorScheme(.dark)
                case .file(let progress):
                    Circle().trim(from: 0, to: max(progress, 0.03))
                        .stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(12)
                }
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
            .frame(width: 56, height: 56)
            .contentShape(Circle())
            .background(isRecording ? Theme.recording : Theme.gradient, in: Circle())
            .overlay(Circle().fill(sheen).allowsHitTesting(false))
            .overlay(Circle().strokeBorder(rim, lineWidth: 1))
            .clearGlass(in: Circle())
            .shadow(color: (isRecording ? Theme.recordingGlow : Theme.lapis).opacity(0.45), radius: 10, y: 4)
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.2), value: isRecording)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Sound flowing outwards from the record button.
private struct LevelBars: View {
    @ObservedObject var meter: LevelMeter
    let isVisible: Bool
    let newestAtTrailing: Bool

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<LevelMeter.count, id: \.self) { index in
                let age = newestAtTrailing ? LevelMeter.count - 1 - index : index
                Capsule()
                    .fill(Theme.ink)
                    .frame(width: 3, height: 3 + 27 * CGFloat(meter.levels[age]))
                    .opacity(1 - Double(age) / Double(LevelMeter.count) * 0.8)
            }
        }
        .animation(.linear(duration: 0.08), value: meter.levels)
        .frame(maxWidth: .infinity)
        .frame(height: 30)
        .opacity(isVisible ? 1 : 0)
        .accessibilityHidden(true)
    }
}

extension Language {
    /// "Uzbek", or "Uzbek (Cyrillic)" when a code is given and the language has variants.
    func name(in interface: InterfaceLanguage, code: String? = nil) -> String {
        let locale = interface.locale
        let name = locale.localizedString(forLanguageCode: base) ?? base
        guard let code, variants.count > 1, code != variants[0] else { return name }
        return "\(name) (\(Language.variantName(code, locale: locale)))"
    }

    /// The name of a variant alone: its script, region, or dialect.
    static func variantName(_ code: String, locale: Locale) -> String {
        guard let suffix = code.split(separator: "-", maxSplits: 1).dropFirst().first.map(String.init) else {
            return locale.localizedString(forLanguageCode: code) ?? code
        }
        if suffix.count == 4, let script = locale.localizedString(forScriptCode: suffix) { return script }
        if suffix.count == 2, let region = locale.localizedString(forRegionCode: suffix) { return region }
        return suffix.replacingOccurrences(of: "-", with: ", ")
    }

    /// The language's name in itself: فارسی, Deutsch.
    var nativeName: String { Locale(identifier: base).localizedString(forLanguageCode: base) ?? base }
}
