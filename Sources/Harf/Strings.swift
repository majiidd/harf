import Foundation

/// The language of Harf's own interface (not of the speech).
enum InterfaceLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case persian = "fa"

    var id: String { rawValue }
    var name: String { self == .english ? "English" : "فارسی" }
    var locale: Locale { Locale(identifier: rawValue) }
    var isRightToLeft: Bool { self == .persian }

    static var system: InterfaceLanguage {
        Bundle.preferredLocalizations(from: ["en", "fa"]).first == "fa" ? .persian : .english
    }

    func callAsFunction(_ text: Text) -> String {
        self == .english ? text.pair.0 : text.pair.1
    }

    /// `0:07`, or `۰:۰۷` in Persian.
    func duration(_ seconds: Int) -> String {
        digits(String(format: "%d:%02d", seconds / 60, seconds % 60))
    }

    func megabytes(_ bytes: Int64) -> String {
        let count = digits(String(Int((Double(bytes) / 1_000_000).rounded())))
        return self == .english ? "\(count) MB" : "\(count) مگابایت"
    }

    func percent(_ fraction: Double) -> String {
        let count = digits(String(Int(fraction * 100)))
        return self == .english ? "\(count)%" : "٪\(count)"
    }

    private func digits(_ text: String) -> String {
        guard self == .persian else { return text }
        return String(text.map { $0.wholeNumberValue.map { Character(UnicodeScalar(0x06F0 + UInt32($0))!) } ?? $0 })
    }

    enum Text {
        case appName, autoDetect, moreLanguages, startHint, dropHint, listening, transcribing
        case record, stop, cancel, clear, copy, copied, typed, openFile, settings, back, quit
        case nothingHeard, microphoneDenied, noMicrophone, unreadableFile, downloadFailed, engineFailed
        case accessibilityNeeded, openSystemSettings
        case interface, shortcut, shortcutOff, shortcutTaken, autoCopy, autoPaste, autoPasteHelp, launchAtLogin
        case languages, languagesHelp, search, privacy

        var pair: (String, String) {
            switch self {
            case .appName: ("Harf", "حرف")
            case .autoDetect: ("Auto-detect", "تشخیص خودکار")
            case .moreLanguages: ("More languages…", "زبان‌های بیشتر…")
            case .startHint: ("Tap the microphone and speak", "روی میکروفون کلیک کنید و صحبت کنید")
            case .dropHint: ("or drop an audio or video file here", "یا فایل صوتی یا ویدیویی را اینجا بیندازید")
            case .listening: ("Listening…", "در حال گوش دادن…")
            case .transcribing: ("Writing it down…", "در حال تبدیل به متن…")
            case .record: ("Start dictation", "شروع ضبط")
            case .stop: ("Stop", "توقف")
            case .cancel: ("Cancel", "لغو")
            case .clear: ("Clear text", "پاک کردن متن")
            case .copy: ("Copy", "کپی")
            case .copied: ("Copied", "کپی شد")
            case .typed: ("Typed and copied", "تایپ و کپی شد")
            case .openFile: ("Open a file…", "باز کردن فایل…")
            case .settings: ("Settings", "تنظیمات")
            case .back: ("Back", "بازگشت")
            case .quit: ("Quit Harf", "خروج از حرف")
            case .nothingHeard: ("No speech heard", "صدایی شنیده نشد")
            case .microphoneDenied: ("Harf can’t use the microphone", "حرف به میکروفون دسترسی ندارد")
            case .noMicrophone: ("No microphone found", "میکروفونی پیدا نشد")
            case .unreadableFile: ("This file has no readable audio", "صدای این فایل قابل خواندن نیست")
            case .downloadFailed: ("Download failed. Try again.", "دانلود ناموفق بود. دوباره تلاش کنید.")
            case .engineFailed: ("Recognition failed", "تشخیص گفتار ناموفق بود")
            case .accessibilityNeeded: ("Copied. Typing needs Accessibility access", "کپی شد. تایپ خودکار به دسترسی Accessibility نیاز دارد")
            case .openSystemSettings: ("Allow…", "اعطای دسترسی…")
            case .interface: ("Interface", "زبان برنامه")
            case .shortcut: ("Shortcut", "کلید میانبر")
            case .shortcutOff: ("Off", "غیرفعال")
            case .shortcutTaken: ("Another app uses this shortcut", "برنامهٔ دیگری از این کلید میانبر استفاده می‌کند")
            case .autoCopy: ("Copy text automatically", "کپی خودکار متن")
            case .autoPaste: ("Type text at the cursor", "تایپ متن در محل نشانگر")
            case .autoPasteHelp: ("After dictation, pastes into the app you were using.", "پس از پایان ضبط، متن در برنامه‌ای که در آن بودید درج می‌شود.")
            case .launchAtLogin: ("Open at login", "اجرا هنگام ورود به مک")
            case .languages: ("Languages you speak", "زبان‌هایی که صحبت می‌کنید")
            case .languagesHelp: ("Auto-detect chooses among these. Fewer is more accurate.", "تشخیص خودکار از بین زبان‌های فعال انجام می‌شود؛ هرچه کمتر باشند، دقت بیشتر است.")
            case .search: ("Search", "جستجو")
            case .privacy: ("Speech never leaves your Mac.", "صدای شما هرگز از مک خارج نمی‌شود.")
            }
        }
    }
}
