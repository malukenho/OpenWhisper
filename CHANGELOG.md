# Changelog

All notable changes to OpenWhisper are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

---

## [Unreleased]

### Added
- **Persistent floating peel** — Replaced the old floating bubble / Dynamic Island variants with a single Wispr-style peel that stays visible near the bottom of the screen, expands on hover, and lets you start dictation with a click. While recording it shows cancel, live waveform, and stop controls; while processing it collapses into a compact status surface.
- **Custom dictation cues** — Added bundled `dictation-start.wav` and `dictation-stop.wav` sounds so recording start/stop now use app-specific audio cues instead of system stock sounds.
- **Automatic output volume ducking** — OpenWhisper now captures the current system output volume and mute state, ducks playback while dictation is active, and restores the exact previous state when recording ends, is cancelled, or is discarded as too short.
- **Dictation progress in History** — The History window now includes a live progress card that turns your cumulative word count into equivalents like phrases, tweets, paragraphs, blog posts, chapters, books, and encyclopedia volumes.
- **@ File Tagging post-processing** — Added a new post-processing action that prefixes file references like `main.swift` with `@` before paste so Cursor and terminal agents can resolve them as context links. Includes preset rules for Cursor, Terminal, iTerm2, and Warp.
- **History audio playback** — Each transcription can retain its original WAV recording and replay it directly from the History window.

### Changed
- **Simplified overlay system** — The peel is now the only floating UI mode. The Dynamic Island options and associated overlay code were removed.
- **Settings refresh** — General settings now describe the always-on floating peel instead of offering multiple overlay modes.
- **README refresh** — Documentation now reflects the floating peel, volume ducking, custom cue sounds, history insights, and file-tagging workflow.

### Fixed
- **Hover stability on the floating peel** — Smoothed hover exit handling to stop rapid expand/collapse flicker.
- **Peel rendering artifacts** — Removed stray outline / square artifacts by clipping the peel cleanly and eliminating peel-mode panel shadow artifacts.
- **Peel positioning** — Lowered the peel closer to the bottom edge so it interferes less with text fields and other app content.

---

## [0.0.2-beta] — 2026-03-05

### Added
- **Mini Dynamic Island overlay style** — A new compact overlay mode that hugs the hardware notch pill. Left side shows a stack of overlapping app icons for all queued jobs (up to 3, plus a count); right side shows an animated green waveform while recording and a `waveform.and.mic` icon while transcribing. Animates out of the notch with a spring bounce on appearance.
- **Audio recording in history** — Every transcription now saves a persistent copy of the original WAV recording to `~/Library/Application Support/OpenWhisper/Recordings/`. A play/pause button (▶ / ⏹) appears in the history list for entries that have audio. Playback stops automatically when the recording finishes. "Clear All" and per-entry delete also remove the associated audio file.
- **Dynamic Island overlay style** — An alternative overlay mode that positions a compact pill at the very top of the display, inside the MacBook notch/menu-bar area, at a window level above the menu bar. Off by default; toggle in **Settings → General → Overlay Style**.
- **Precise window targeting via Accessibility API** — At recording start, OpenWhisper now captures the `AXUIElement` of the focused window (not just the app). When pasting, it raises that specific window within the app's z-order — meaning the correct browser window or iTerm2 pane is always targeted, even if you have multiple open.
- **Settings revamp with tabs** — Settings is now split across three tabs: **General**, **Whisper**, and **Post-Processing**. Section cards use the macOS 26 liquid glass material with a graceful fallback for earlier versions.
- **Transcription queue** — Multiple recordings can be queued while a previous one is still being processed. Results are pasted into the correct target app in the order they were recorded.
- **Multi-job overlay** — The floating recording bubble now stacks one row per active job with live state indicators.
- **Menu bar queue count** — The menu bar menu shows how many jobs are in flight while processing is ongoing.
- **Target app icon in recording overlay** — Each job row shows the icon of the application that will receive the transcription.

### Fixed
- **Paste targeting** — The target application is now explicitly activated before sending Cmd+V, ensuring keyboard focus is restored and the paste always lands in the correct text field.

---

## [1.0.0] — initial release

### Added
- Menu bar app with Push-to-Talk (`FN` hold) and Hands-Free (double-tap `FN`) recording modes
- Local transcription via the `openai-whisper` CLI — audio never leaves your Mac
- Floating waveform overlay during recording
- Animated "Transcribing…" indicator during processing
- Post-processing rules per app: pass-through, macOS Shortcut, or Gemini AI
- Transcription history viewer
- Configurable Whisper model, language, and initial prompt
- Clipboard restore option (opt-out of keeping transcription on clipboard)
- Accessibility permission check and prompt in Settings
