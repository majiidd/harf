<div align="center">
<img src="docs/icon.png" width="112" alt="">

# Harf · حرف

**Speak. It writes.** A tiny menu bar app that turns speech into text, on your Mac and nowhere else.

[![CI](https://github.com/majiidd/harf/actions/workflows/ci.yml/badge.svg)](https://github.com/majiidd/harf/actions/workflows/ci.yml)

[فارسی](README.fa.md)

<img src="docs/recording-en.png" width="300" alt="Recording in English"> <img src="docs/done-fa.png" width="300" alt="Finished Persian text, in the Persian interface">
</div>

In Persian, *harf* (حرف) means both **speech** and **a letter of the alphabet**. This app turns one into the other.

- **Offline.** Recognition runs on your Mac. Harf goes online only when you add a language.
- **Finds the language itself.** Persian and English are built in, and more than 70 other languages are one click away.
- **Dictation and files.** Press `⌃⌥H` in any app and speak, or drop in a voice message, recording or video.
- **Text where you need it.** It is copied when you stop, and can also be typed at your cursor.
- **Persian and English interface**, right-to-left done properly, in Liquid Glass on macOS 26 and later.

## Install

Harf needs macOS 14 or later.

| Your Mac | Download |
|---|---|
| **M series** (M1 and later) | [Harf-apple-silicon.zip](https://github.com/majiidd/harf/releases/latest/download/Harf-apple-silicon.zip) |
| **Intel** | [Harf-intel.zip](https://github.com/majiidd/harf/releases/latest/download/Harf-intel.zip) |

1. Unzip it and move Harf to Applications.
2. Open it. macOS blocks it the first time, because Harf is not signed with a paid Apple developer account.
3. Go to *System Settings → Privacy & Security* and click **Open Anyway**.

After an update, macOS may ask for the microphone and Accessibility permissions again.

### Build it yourself

You need [Rust](https://rustup.rs) and Apple's Command Line Tools (`xcode-select --install`), not the full Xcode.

```bash
git clone https://github.com/majiidd/harf.git && cd harf
make setup     # builds the speech library, downloads the built-in models (75 MB)
make install   # builds Harf and copies it to /Applications
```

## Use

| To | Do this |
|---|---|
| Dictate | Press `⌃⌥H`, speak, press it again. Or click ح in the menu bar, then the microphone. |
| Transcribe a file | Drop it on ح or on the window, or use *Open With → Harf* in Finder. |
| Fix a word | Edit the text in the window, then click Copy. |
| Start over | Click the eraser to clear the text. |
| Cancel | Press `Esc` in the window, or click ✕. |
| Add a language | Settings → Languages you speak (30–40 MB each). |
| Type at the cursor | Settings → Type text at the cursor. macOS asks for Accessibility access, which Harf uses only to press ⌘V. |

From a terminal: `Harf.app/Contents/MacOS/Harf --transcribe voice.ogg [--lang fa]`

## Good to know

- Each recording is recognized in **one** language. So English words inside a Persian sentence may come out wrong.
- Auto-detect chooses among the languages you turned on. Fewer languages, fewer mistakes.
- The model sometimes leaves out the Persian half-space (`زمینهای` for `زمین‌های`).
- WebM files are not supported, because macOS cannot read them.
- A build you sign ad hoc (the default) has to be given its permissions again after each rebuild. Set `CODESIGN_IDENTITY` to avoid that.

## Develop

```bash
make test                         # real models on real recordings
HARF_NETWORK_TESTS=1 make test    # also downloads a language
```

| Folder | What is in it |
|---|---|
| `Sources/HarfCore` | Recognition, language choice, audio, model downloads. No interface. |
| `Sources/Harf` | The app, in SwiftUI and AppKit. All interface text is in `Strings.swift`. |
| `scripts` | Setup, packaging, icon. Upstream versions are pinned in `versions.sh`. |

Every push to `develop` is tested and built on an M-series and an Intel Mac. To publish a release, set the new version in `Resources/Info.plist`, push that, then push a matching tag:

```bash
git tag v0.0.2 && git push origin v0.0.2
```

To update the models, change `versions.sh` and run `scripts/update-catalog.py`. Every download is checked against the checksum recorded there.

## License

[Apache-2.0](LICENSE). Harf stands on [tinyasr](https://github.com/dkaraush/tinyasr) and others: see [THIRD_PARTY.md](THIRD_PARTY.md).
