# Conference Companion

<div align="center">

<img src="ConferenceCompanion/Resources/Assets.xcassets/AppIcon.appiconset/icon_256.png" width="128" height="128" alt="Conference Companion">

![Version](https://img.shields.io/badge/version-0.1.0-blue.svg)
![Platform](https://img.shields.io/badge/platform-macOS%2014+-lightgrey.svg)
![Swift](https://img.shields.io/badge/Swift-5-orange.svg)
![Built with Claude Code](https://img.shields.io/badge/built%20with-Claude%20Code-8A2BE2.svg)

**A macOS companion for live conference sessions**

Record the speaker, take timestamped notes, capture slides, then get an on-device
transcript and a shareable AI summary — all from one window.

Built for **GTC 2026** (June 1 / 3 / 4), in person.

<br>

<img src="docs/screenshot.png" width="920" alt="Reviewing a session in Conference Companion — synced transcript, AI-generated chapters, and a shareable summary">

</div>

---

## ✨ Features

- 🎙️ **Live Recording** — record the speaker with a real-time waveform, timer, and pause/resume
- ⌨️ **Timestamped Notes** — type as you listen; every note is stamped with the recording clock
- ⭐ **One-Tap Markers** — bookmark key moments with ⌘M
- 📷 **Slide Capture** — shoot slides with your iPhone via Continuity Camera (⌘P), with Vision OCR
- 🖥️ **Screen Capture** — for online meetings, snapshot the screen as a slide (⌘⇧S, optional 3s delay)
- 📄 **PDF Import** — bring in a slide deck PDF (with preview + page range)
- 🗣️ **On-Device Transcription** — fully offline via WhisperKit; no venue network, no cloud API
- ▶️ **Review Mode** — timeline scrubber synced to the transcript, slide filmstrip, tappable chapters
- ✨ **AI Summary & Chapters** — TL;DR, key points, action items, quotes, plus YouTube-style chapters
- 📚 **Event Digest** — roll several sessions up into one event overview
- 🌏 **Bilingual UI** — English / Traditional Chinese, with an independent language for AI output
- 📤 **Export** — copy a shareable summary, save Markdown, or export a `.zip` with slide images
- 🗂️ **Organized** — sessions grouped by day and event, full-text search, and a ⌘K command palette

---

## 🖥️ How It Works

```
┌──────────────────────────────────────────────────────────────────┐
│                                                                    │
│  1. Start a session  ──→  🎙️ Record speaker + 🌊 live waveform     │
│                                                                    │
│  2. As you listen    ──→  ⌨️ Notes   ⭐ Markers   📷 Slides (OCR)  │
│                                                                    │
│  3. Press Stop       ──→  🗣️ On-device transcript (WhisperKit)     │
│                           (offline · battery-friendly)             │
│                                                                    │
│  4. Generate         ──→  ✨ AI summary + chapters (Claude / API)  │
│                                                                    │
│  5. Share            ──→  📤 Markdown · shareable text · .zip      │
│                                                                    │
└──────────────────────────────────────────────────────────────────┘
```

Media lives under `~/Library/Application Support/ConferenceCompanion/<sessionID>/`.

---

## 🚀 Quick Start

### Build from Source

```bash
# Install XcodeGen if you don't have it
brew install xcodegen

cd ~/Documents/workspace/ConferenceCompanion

# Generate the .xcodeproj from project.yml
xcodegen generate

# Open and run (Scheme: ConferenceCompanion)
open ConferenceCompanion.xcodeproj
```

Press ▶ in Xcode to build and run.

> `project.yml` is the source of truth — the `.xcodeproj` is generated and not tracked in git.

---

## 🔐 First Launch

The app requests permissions the first time each feature is used:

1. **Microphone** — to record the speaker
2. **Camera** — to capture slides (including iPhone Continuity Camera)
3. **Speech Recognition** — for on-device transcription
4. **Screen Recording** — only for the online-meeting screenshot feature
   (enable it in *System Settings ▸ Privacy & Security ▸ Screen Recording*, then relaunch)

For AI summaries, add an **Anthropic API key** (or any OpenAI-compatible endpoint)
under *Settings ▸ Language / AI*. On the first transcription, WhisperKit downloads the
selected model once (needs network); everything after that is offline.

---

## ⌨️ Usage

1. Click **＋** (or ⌘K → *Start New Recording*) and fill in the session details
2. Take notes as you listen — press **Enter** to add a timestamped note
3. Press **⌘M** to mark a highlight; **⌘P** to capture a slide; **⌘⇧S** to screenshot the screen
4. Press **Stop** — the transcript is generated on-device automatically
5. In Review, press **✨ Generate Summary** for a TL;DR, key points, action items, and chapters
6. **Share / Export** to copy the summary, save Markdown, or export a `.zip` with slides

---

## ⚙️ Settings

| Setting | Options | Default |
|---------|---------|---------|
| App Language | Follow System, English, 繁體中文 *(applied on relaunch)* | Follow System |
| Summary Output Language | Follow App, English, 繁體中文 *(applied immediately)* | Follow App |
| Transcription Source | On-device, Cloud *(Phase 2 — falls back to on-device)* | On-device |
| Transcription Timing | Batch after stop, Live | Batch after stop |
| Default Speaker Language | English (US/UK), 中文 (繁/简), 日本語, 한국어 | English (US) |
| On-Device Model (Whisper) | tiny, base, small, large-v3 | base |
| AI Provider | Anthropic (Claude), OpenAI-compatible | Anthropic |
| Model | e.g. `claude-sonnet-4-6` (Anthropic) or any model name | `claude-sonnet-4-6` |

The UI language and the AI summary language are independent — e.g. a Chinese UI can still
produce English summaries, and vice versa.

---

## 🏗️ Architecture

```
ConferenceCompanion/
├── App/
│   ├── ConferenceCompanionApp.swift   # Entry point: WindowGroup + Settings + MenuBarExtra
│   ├── RecordingCoordinator.swift     # Central controller (record, capture, transcribe, AI)
│   └── AudioPlayerModel.swift         # Review-page playback
├── Models/
│   └── Models.swift                   # SwiftData @Model: Session, Note, SlideCapture,
│                                      #   TranscriptSegment, Chapter, Marker
├── Services/
│   ├── AppSettings.swift              # UserDefaults-backed settings + language enums
│   ├── AppRelauncher.swift            # Relaunch to apply a changed UI language
│   ├── AudioRecorder.swift            # AVAudioRecorder + live level / waveform
│   ├── AudioInput.swift               # CoreAudio input-device selection
│   ├── TranscriptionProvider.swift    # Protocol: on-device / cloud are interchangeable
│   ├── WhisperTranscriber.swift       # WhisperKit (Core ML) on-device transcription
│   ├── OCRService.swift               # Vision OCR for slides
│   ├── SlideCaptureService.swift      # AVCapture camera (Continuity Camera)
│   ├── ScreenCaptureService.swift     # ScreenCaptureKit screenshot
│   ├── SummarizerService.swift        # Claude / OpenAI-compatible, bilingual prompts
│   ├── ExportService.swift            # Markdown / .zip export
│   └── Storage.swift                  # On-disk media layout
├── Views/
│   ├── ContentView.swift              # Split view + new-session sheet + digest
│   ├── SidebarView.swift              # Sessions grouped by day / event
│   ├── LiveCaptureView.swift          # In-progress recording UI
│   ├── ReviewView.swift               # Playback + transcript + slides + summary
│   ├── SettingsView.swift             # Settings (Language, Transcription, AI, …)
│   ├── CameraCaptureView.swift        # Camera capture sheet
│   ├── PDFImportView.swift            # PDF slide import with preview
│   ├── CommandPalette.swift           # ⌘K command palette
│   └── Components/                     # DesignSystem, UIComponents, WaveformView
└── Resources/
    ├── Localizable.xcstrings          # String Catalog (zh-Hant source + English)
    └── Assets.xcassets/
```

### Tech Stack

- **Language:** Swift 5
- **UI:** SwiftUI (+ MenuBarExtra, Settings scene)
- **Data:** SwiftData (`@Model`)
- **Audio:** AVAudioRecorder
- **Transcription:** WhisperKit (Core ML, on-device)
- **Slides:** AVCapture (Continuity Camera) + ScreenCaptureKit + PDFKit, with Vision OCR
- **AI:** Anthropic Claude / any OpenAI-compatible endpoint (URLSession)
- **Localization:** String Catalog (`Localizable.xcstrings`, zh-Hant source + English)
- **Build:** XcodeGen + xcodebuild

---

## 📋 Requirements

- macOS 14+ (developed on macOS 26 / Xcode 26.5)
- Xcode 16+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- An Anthropic API key, or an OpenAI-compatible endpoint, for AI summaries (optional)

---

## 📍 On-Site Tips

- Use AirPods or an external mic to capture the speaker more clearly
- Some sessions prohibit recording/photography — check the on-site signage and agenda rules first
- On-device transcription for long sessions takes a while; transcribe after the session if you can

---

Built with assistance from Claude Code 🤖
