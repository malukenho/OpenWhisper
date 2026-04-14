<div align="center">

# 💬 OpenWhisper

**Your voice, instantly transcribed. Right where you need it.**

OpenWhisper is a free, open-source macOS menu bar app that transcribes your speech locally — no cloud, no subscriptions, no privacy trade-offs. Hold `FN` or click the floating peel, speak, release. Done.

[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-black?logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9-orange?logo=swift)](https://swift.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

</div>

---

## ✨ Why OpenWhisper?

Tired of switching windows to dictate text? OpenWhisper lives quietly in your menu bar and pastes transcriptions directly into **whatever you're typing in** — your code editor, Slack, email, anything.

- 🔒 **100% local** — Powered by [OpenAI Whisper](https://github.com/openai/whisper) running on *your* machine. Audio never leaves your Mac.
- ⚡ **Instant paste** — Transcription appears right where your cursor is, no copy-paste required.
- 🎯 **Accurate** — Choose from 10+ Whisper models, from lightning-fast `tiny` to studio-grade `large-v3`.
- 🌍 **Multilingual** — Detect language automatically or pin it to one of 20+ supported languages.
- 🧠 **AI post-processing** — Optionally run transcriptions through Gemini AI or a macOS Shortcut before pasting (format code, fix grammar, translate — your rules).
- 🏷️ **File tagging for coding assistants** — Auto-prefix file references like `user.js` with `@` before paste so Cursor and terminal agents can resolve them as context links.
- 🎙️ **Two recording modes** — Push-to-Talk (hold `FN`) or Hands-Free (double-tap `FN`).
- 🫧 **Persistent floating peel** — A tiny Wispr-style peel stays visible near the bottom of the screen, expands on hover, and can start dictation with a click.
- 🔉 **Automatic volume ducking** — OpenWhisper lowers your Mac's output volume while recording and restores the exact previous level when dictation ends.
- 🔔 **Custom dictation cues** — Bundled start/stop sounds play when recording begins and ends.
- 🔀 **Switch apps freely while transcribing** — The target app is locked in at the moment you start recording. Walk away, switch windows, do something else — OpenWhisper will re-focus the right app and paste when it's done.
- 📈 **History insights** — The History window shows progress cards like “you dictated 15 tweets” based on your cumulative word count.
- 📋 **Transcription queue** — Start a new recording while the previous one is still being transcribed. Jobs stack up in the overlay and are processed one by one; each result is pasted into its own target app in order.
- 🔊 **Playback-ready history** — Each history entry can keep its original WAV recording for replay later.

---

## 🖥️ System Requirements

| | |
|---|---|
| **macOS** | 13 Ventura or later |
| **Architecture** | Apple Silicon (M1/M2/M3) or Intel |
| **Dependencies** | `whisper` CLI, `ffmpeg` |

---

## 🚀 Installation

### Step 1 — Install dependencies via Homebrew

```bash
# Install Homebrew if you don't have it
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# Install ffmpeg
brew install ffmpeg

# Install the openai-whisper Python package
pip3 install openai-whisper
```

> **Apple Silicon users:** Whisper runs natively on the Neural Engine — transcription is fast even on `small` and `medium` models.

### Step 2 — Build OpenWhisper

1. Clone this repository:
   ```bash
   git clone https://github.com/malukenho/open-whisper.git
   cd open-whisper/OpenWhisper
   ```

2. Open the project in Xcode:
   ```bash
   open OpenWhisper.xcodeproj
   ```

3. Press **⌘R** to build and run, or choose **Product → Archive** to create a distributable `.app`.

### Step 3 — First launch

1. **Grant Accessibility permission** — macOS will prompt you. This is required for the global `FN` key hotkey. You can also open *System Settings → Privacy & Security → Accessibility* and enable OpenWhisper manually.

2. **Set binary paths** in Settings (`⌘,`):
   | Field | Default | Find with |
   |---|---|---|
   | Whisper CLI Path | `/opt/homebrew/bin/whisper` | `which whisper` |
   | FFmpeg Path | `/opt/homebrew/bin/ffmpeg` | `which ffmpeg` |

3. You're ready. A **💬 speech bubble** appears in your menu bar.

---

## 🎤 How to Use

### Push-to-Talk (default)
1. Click into any text field in any app
2. **Hold** the `FN` key — recording starts
3. **Release** `FN` — Whisper transcribes and the text is pasted instantly

### Floating Peel
1. Hover the small peel near the bottom of the screen
2. Click it to start dictation instantly
3. Click the stop button in the expanded peel to finish, or cancel with `×`

### Hands-Free Mode
1. **Double-tap** `FN` — recording starts
2. **Single-tap** `FN` — recording stops and transcription begins

> 💡 A persistent floating peel stays visible near the bottom of the screen so you always know dictation is ready. It expands on hover, shows live recording controls and waveform while listening, and switches into a compact processing state while queued jobs are being transcribed.

> 🔉 While recording, OpenWhisper ducks your Mac's output volume so you can speak over music, videos, or calls. Your previous volume and mute state are restored automatically when dictation ends.

> 🤫 **Silent environments** — OpenWhisper works great in quiet places like libraries, meetings, or open offices. Just speak in a low voice or a whisper; the `small` or `medium` model picks it up clearly. No need to speak loudly — the audio never leaves your Mac.

---

## ⚙️ Configuration

Open **Settings** (`⌘,`) from the menu bar icon.

### General Behavior
| Option | Description |
|---|---|
| **Copy result to clipboard** | When disabled, OpenWhisper pastes the transcription and then restores your previous clipboard contents. |
| **Floating peel** | Always-on Wispr-style peel near the bottom of the screen. Hover to expand, click to start dictation. |

### Whisper Configuration
| Option | Description |
|---|---|
| **Model** | Accuracy vs. speed trade-off. `base` is a great default; `turbo` is fastest; `large-v3` is most accurate. |
| **Language** | Force a language for faster, more accurate results. Leave on *Auto-detect* for multilingual use. |
| **Initial Prompt** | Prime Whisper with domain context, e.g. `"The following is a Swift developer discussing Xcode."` |

### Model Reference
| Model | Speed | Best for |
|---|---|---|
| `tiny` / `tiny.en` | ⚡⚡⚡⚡ | Quick notes, simple dictation |
| `base` / `base.en` | ⚡⚡⚡ | **Recommended default** |
| `small` / `small.en` | ⚡⚡ | Better accuracy, still fast |
| `medium` / `medium.en` | ⚡ | High accuracy |
| `large-v3` | 🐢 | Maximum accuracy |
| `turbo` | ⚡⚡⚡⚡ | Near-`large` quality at `tiny` speed |

### Post-Processing Rules
Route transcriptions through custom logic per app:
- **Pass-through** — paste as-is
- **macOS Shortcut** — run any Shortcut (e.g. grammar fix, translation)
- **Gemini AI** — apply a custom prompt via the Gemini API (API key required)
- **@ File Tagging** — automatically rewrite file references like `main.swift` to `@main.swift` for Cursor, Terminal, iTerm2, Warp, and other code-assistant workflows

### History Window
- Review every transcription with timestamp and optional processing source
- Replay saved WAV recordings directly from history
- See cumulative “dictation progress” equivalents like phrases, tweets, blog posts, and books

---

## 🔐 Privacy

OpenWhisper is designed with privacy as a first principle:

- Audio is processed **entirely on-device** using the local Whisper binary
- No audio data is ever uploaded or stored permanently
- The clipboard is automatically restored after pasting if you disable "Copy to clipboard"
- Gemini AI post-processing is **opt-in** and only processes the *text* output, never raw audio

---

## 🛠️ Troubleshooting

**FN key not working**
> Make sure Accessibility permission is granted in *System Settings → Privacy & Security → Accessibility*.

**"Failed to run whisper" in console**
> Verify the Whisper CLI path in Settings. Run `which whisper` in Terminal and paste the result.

**Transcription is slow**
> Switch to a smaller model (`tiny` or `base`) or the `turbo` model in Whisper Configuration settings.

**Wrong language detected**
> Pin the language explicitly in Whisper Configuration settings.

**The floating peel is in the way**
> It lives very close to the bottom edge of the screen by design. If you still want it adjusted, tweak the bottom offset in `TranscriptionManager.updatePersistentPeelOverlay()`.

---

## 🤝 Contributing

Pull requests are welcome! For major changes please open an issue first.

1. Fork the repo
2. Create a feature branch: `git checkout -b feat/my-feature`
3. Commit your changes
4. Open a Pull Request

---

## 📄 License

MIT © [Jefersson Nathan](https://github.com/malukenho)
