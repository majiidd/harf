import HarfCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: Settings

    private var t: InterfaceLanguage { settings.interface }

    var body: some View {
        VStack(spacing: 10) {
            GlassGroup {
                HStack {
                    IconButton(symbol: "chevron.backward", label: t(.back)) { model.page = .main }
                    Spacer()
                    Text(t(.settings)).font(.system(size: 13, weight: .semibold))
                    Spacer()
                    IconButton(symbol: "power", label: t(.quit)) { NSApp.terminate(nil) }
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    general
                    languages
                    Label(t(.privacy), systemImage: "lock.fill")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .scrollIndicators(.never)
        }
        .font(.system(size: 13))
        .padding(14)
    }

    // MARK: General

    private var general: some View {
        Card {
            row(t(.interface)) {
                Picker("", selection: $settings.interface) {
                    ForEach(InterfaceLanguage.allCases) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            Divider()
            row(t(.shortcut), note: model.shortcutIsTaken ? t(.shortcutTaken) : nil) {
                ChoiceMenu(label: t(.shortcut), values: Shortcut.allCases, selection: $settings.shortcut) {
                    $0.symbols ?? t(.shortcutOff)
                }
            }
            Divider()
            toggle(t(.autoCopy), isOn: $settings.autoCopy)
            Divider()
            toggle(
                t(.autoPaste), note: t(.autoPasteHelp),
                isOn: Binding(get: { settings.autoPaste }, set: model.setAutoPaste)
            )
            Divider()
            toggle(
                t(.launchAtLogin), isOn: Binding(get: { model.launchesAtLogin }, set: model.setLaunchesAtLogin)
            )
        }
    }

    private func toggle(_ title: String, note: String? = nil, isOn: Binding<Bool>) -> some View {
        row(title, note: note) {
            Toggle(title, isOn: isOn).toggleStyle(.switch).controlSize(.mini).labelsHidden()
        }
    }

    private func row(_ title: String, note: String? = nil, @ViewBuilder control: () -> some View) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let note { Text(note).font(.system(size: 11)).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 8)
            control()
        }
        .frame(minHeight: 24)
    }

    // MARK: Languages

    private var languages: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t(.languages)).font(.system(size: 12, weight: .semibold))
            Text(t(.languagesHelp)).font(.system(size: 11)).foregroundStyle(.secondary)
            if let notice = model.notice, notice.text == .downloadFailed {
                Text(t(notice.text)).font(.system(size: 11)).foregroundStyle(.orange)
            }
            Card {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("", text: $model.languageFilter, prompt: Text(t(.search)))
                        .textFieldStyle(.plain)
                        // AppKit's field does not mirror its placeholder, so place it in fixed directions.
                        .multilineTextAlignment(t.isRightToLeft ? .trailing : .leading)
                        .environment(\.layoutDirection, .leftToRight)
                        .accessibilityLabel(t(.search))
                }
                ForEach(shownLanguages) { language in
                    Divider()
                    languageRow(language)
                }
            }
        }
    }

    /// The user's languages first, then the rest by name.
    private var shownLanguages: [Language] {
        let filter = model.languageFilter.trimmingCharacters(in: .whitespaces)
        let all = model.store.catalog.languages
            .filter { language in
                filter.isEmpty || InterfaceLanguage.allCases.contains {
                    language.name(in: $0).localizedCaseInsensitiveContains(filter)
                } || language.nativeName.localizedCaseInsensitiveContains(filter)
            }
            .sorted { $0.name(in: t).compare($1.name(in: t), locale: t.locale) == .orderedAscending }
        let isSpoken = { (language: Language) in settings.languages.contains(language.base) }
        return all.filter(isSpoken) + all.filter { !isSpoken($0) }
    }

    private func languageRow(_ language: Language) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(language.name(in: t))
                if language.nativeName != language.name(in: t) {
                    Text(language.nativeName).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            let isSpoken = settings.languages.contains(language.base)
            if isSpoken, language.variants.count > 1 {
                ChoiceMenu(label: language.name(in: t), values: language.variants, selection: Binding(
                    get: { settings.code(for: language) }, set: { settings.variants[language.base] = $0 }
                )) {
                    Language.variantName($0, locale: t.locale)
                }
            }
            if let progress = model.downloads[language.model.file] {
                Text(t.percent(progress)).font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
                ProgressView(value: progress).frame(width: 44)
            } else {
                if !model.isInstalled(language) {
                    Label(t.megabytes(language.model.size), systemImage: "arrow.down.circle")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Toggle(language.name(in: t), isOn: Binding(
                    get: { isSpoken }, set: { model.setSpoken(language, $0) }
                ))
                .toggleStyle(.switch).controlSize(.mini).labelsHidden()
                .disabled(isSpoken && settings.languages.count == 1)
            }
        }
        .frame(minHeight: 30)
    }
}

private struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(12)
            .pane(cornerRadius: 16)
    }
}
