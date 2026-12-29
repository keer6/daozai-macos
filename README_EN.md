<div align="center">

<img src="assets/AppIcon-1024.png" width="112" alt="Daozai for macOS" />

# Daozai for macOS (岛仔)

**One native Dynamic Island for your entire macOS desktop.**

Built from scratch in **Swift + SwiftUI + AppKit** with zero third-party dependencies, inspired by the open-source [Renly1994/xiaotang-daozai](https://github.com/Renly1994/xiaotang-daozai) project.

[![Latest Release](https://img.shields.io/github/v/release/keer6/daozai-macos?color=7955b8&label=Latest)](https://github.com/keer6/daozai-macos/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-14%2B%20(Apple%20Silicon%20%2F%20Intel)-000000?logo=apple)](https://github.com/keer6/daozai-macos/releases/latest)
[![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20AppKit-F05138?logo=swift&logoColor=white)](Package.swift)
[![License](https://img.shields.io/badge/License-MIT-3cbf91)](LICENSE)
[![Inspired By](https://img.shields.io/badge/Inspired%20by-xiaotang--daozai-7955b8)](https://github.com/Renly1994/xiaotang-daozai)

[简体中文](README.md) · **English** · **[Download macOS Release](https://github.com/keer6/daozai-macos/releases/latest)** · [Changelog](CHANGELOG.md) · [Attribution](NOTICE)

</div>

> **Open-Source Attribution**: Daozai for macOS is an independent, clean-room native Swift/AppKit implementation inspired by the visual language, notch geometry, skins, vector pet companion, and UX of **[xiaotang-daozai](https://github.com/Renly1994/xiaotang-daozai)** (MIT License, Windows / Rust + egui). If you use Windows, please support and star the original repository! See [NOTICE](NOTICE) for full attribution.

![Eight Native & Dynamic Skins Preview](assets/preview-skins.png)

![Fourteen Modules & Apple Silicon Monitor Preview](assets/preview-pages.png)

---

## Highlights

### 1. Native macOS Dynamic Island & Ecosystem Integration
- **Non-activating Floating `NSPanel`**: Control music, log water, copy OTP codes, or run Shortcuts without stealing focus from your foreground app. Supports full-screen Spaces, pixel-exact hit-testing, click-through pass-through mode, and optional screen-capture hiding (`NSWindow.sharingType = .none`).
- **MacBook Hardware Notch & Multi-Edge Docking**: Automatically hugs the physical MacBook notch with customizable wing height (`28–40pt`), alignment (`inward` / `balanced`), and smart `+N` overflow pills. Also docks to the **left or right screen edge** as a `36pt` vertical strip, or follows your mouse across multi-monitor setups.
- **Eight Native & Dynamic Skins × Two Shapes**: Classic Black, Cream, Frosted Light, Frosted Dark, **Liquid Glass** (macOS 26+ native `NSGlassEffectView` with graceful fallback), **Floating Cloud** (album-art tint & cursor glow), **Snowfall**, and **Gentle Rain** — each available in Notch or Capsule shape with accessibility motion/transparency reduction and optional **OLED burn-in pixel shift**.
- **`daozai://` URL Scheme & Apple Shortcuts**: Push live island notifications, switch modules, launch countdown timers, or trigger Workbench commands from terminal scripts, CI hooks, Raycast, Alfred, or Apple Shortcuts — plus run pinned macOS Shortcuts directly inside the Toolbox.
- **Zero-Permission macOS Focus Mode & Meeting Quiet Mode**: Automatically detects active macOS Focus / Do Not Disturb states (`~/Library/DoNotDisturb/DB/Assertions.json`, zero extra permissions) and active meetings/camera/mic to silence non-critical toasts and show a subtle crescent badge.
- **Global & Secondary Action Hotkeys**: Customizable toggle shortcut (`⌥Space` / `⌃Space` / `⌘⇧D`) plus optional dedicated action hotkeys (`⌃⌥M` Minimal Strip · `⌃⌥P` Mouse Pass-Through · `⌃⌥C` Screen Color Picker · `⌃⌥W` Workbench), trackpad two-finger swipe gestures, hover-dot switching, and `1`–`9` / `Space` / `Esc` keyboard navigation.
- **Bilingual UI (EN / ZH) & Safe In-App Updates**: Instant system-following or manual Simplified Chinese / English toggle across all 14 modules and Settings, 3-step first-run onboarding, sanitized JSON config backup/restore, and SHA-256 verified in-app updates with automatic rollback.

### 2. Vector Pet Companion
- Faithful port of Daozai's expressive vector mascot: follows your cursor, blinks naturally, wears headphones & sings while music plays, squints during Pomodoro focus, hugs a battery when low, runs a desk fan under heavy CPU load, and naps with a blanket late at night.

### 3. Fourteen Built-in Productivity Modules
1. **Music & Synced Lyrics**: Native Apple Music, Spotify, NetEase Music, and global `media-control` playback; **collapsed mini album artwork + 2pt live playback progress line**; ambient artwork color glow & smooth track crossfade; click artwork to jump to player; CoreAudio output switcher; LRCLIB + NetEase synced LRC lyrics with inline offset controls.
2. **Pomodoro Focus**: Dual Focus / Break ring timer with collapsed live countdown, chime, and system notifications.
3. **Health & Hydration**: Daily water progress ring (log / undo / scheduled reminders) and stand-up break alerts.
4. **File Shelf & Clipboard History**: Drag files onto the edge to stage; **true multi-file drag-out** (`NSView.beginDraggingSession`) to Finder/WeChat/Slack; AirDrop; batch **ZIP**, **JPEG compress**, **lossless PNG conversion (HEIC/WebP/JPG → PNG)**, **50% PNG resize**, **vertical stitch**, and **PDF merge (`PDFKit`)**; 100% on-device **Apple Vision OCR & PDF text extraction** (with 1-click "To Tasks"); 30-item text & screenshot clipboard history (skips password managers) plus **opt-in, explicitly user-confirmed AI Translate / Polish**.
5. **Tasks (Todo)**: Single, daily, weekday, and weekly recurring rules, **scheduled reminder times (`HH:mm`) with chronological sorting**, and automatic midnight rollover.
6. **Calendar & Lunar**: Native macOS EventKit + **HTTPS / `webcal://` `.ics` subscriptions** + local events, automatic meeting link detection (**1-click Join** for Zoom, Google Meet, Teams, Feishu, Tencent Meeting, DingTalk), 5/10/15-min advance alerts, full 5/6-week calendar grid, and Lunar dates.
7. **Weather**: Dual providers (**Open-Meteo** free no-key + **QWeather** with Keychain key & 5,000/mo budget guard), multi-city switcher, interactive **Solar Arc** sunrise/sunset trajectory, and 7-day dual temperature sparkline.
8. **Time Island**: Unified 16-hour scrubbable sky timeline fusing hourly weather, today's meetings, and active tasks with a 1-click **Roam** auto-preview.
9. **System Performance (Apple Silicon Native)**: Real-time per-core CPU, Apple Silicon GPU utilization & VRAM, SoC temperature, total system power (W), memory, disk I/O, and network sparklines; click CPU/RAM for **Top 5 processes**; configurable collapsed bar metric (CPU / RAM / Net / Power).
10. **Wireless & Bluetooth**: Battery rings for AirPods (L / R / Case), Magic Keyboard/Mouse/Trackpad, and HID peripherals with transient-nil caching, reconnect debounce, and ≤20% low-battery alerts.
11. **AI Quota Monitor**: Tracks DeepSeek, GLM Coding Plan, MiniMax Coding Plan, OpenCode Go, NewAPI / OneAPI / Sub2API / generic HTTPS relays, and local Codex / Kimi / Kiro / read-only Claude Code usage — all secrets stored strictly in macOS Keychain.
12. **IMAP Mail & OTP**: Native `Network.framework` TLS IMAP4rev1 client (QQ, 163, 126, iCloud, Gmail, custom TLS 993+) with inbox search, Unread / OTP filters, inline reader, and multilingual verification code 1-click copy.
13. **Workbench**: Natural-language command bar (`focus 25`, `timer 5 tea`, `todo buy milk`, `skin snowfall`), 1-click Markdown Daily Report generator, and pinned quick notes.
14. **Toolbox**: Independent multi-countdown timers (`1m/3m/5m/10m/15m`), 15-city World Clock, zero-permission native `NSColorSampler` screen color picker (`HEX` / `RGB` / `HSL`), and **Apple Shortcuts** quick launcher.

---

## `daozai://` URL Scheme Automation

Trigger Daozai directly from CLI scripts, build hooks, Raycast, Alfred, or Apple Shortcuts:

```bash
# Push a custom notification with progress bar or HTTPS action button
open "daozai://toast?title=Build%20Succeeded&detail=62%20tests%20passed&icon=checkmark.circle.fill&color=30D158"

# Jump directly to any module (music, focus, shelf, todo, calendar, workbench, toolbox, ...)
open "daozai://page/workbench"

# Start an independent quick countdown timer (1–240 minutes)
open "daozai://timer?m=10&label=Pour%20Over"

# Execute a natural-language Workbench command
open "daozai://cmd?q=focus%2025"

# Quick toggles: toggle | expand | collapse | minimal | passthrough | awake | pickcolor | settings
open "daozai://pickcolor"
```

---

## Installation

### Homebrew (Recommended)

```bash
brew tap keer6/daozai https://github.com/keer6/daozai-macos
brew install --cask daozai
```

### GitHub Releases

Download the Universal (`arm64` + `x86_64`) `.dmg` or `.zip` from **[Latest Releases](https://github.com/keer6/daozai-macos/releases/latest)** and verify with `shasum -a 256 -c SHA256SUMS.txt`.

> **First Launch**: This open-source build is ad-hoc signed without paid Apple Developer ID notarization. Right-click `Daozai.app` → **Open**, or run `xattr -cr /Applications/Daozai.app`.
> **Optional Global Now-Playing Lyrics**: Run `brew install media-control` to enable lyrics and controls for browsers, NetEase Music, and QQ Music alongside native Apple Music & Spotify.

---

## Build from Source

Requires **macOS 14+** and **Xcode (Swift 5.10+)** — zero external SwiftPM dependencies.

```bash
git clone https://github.com/keer6/daozai-macos.git
cd daozai-macos

# Run unit test suite
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test

# (Recommended, one-time) Create a local signing certificate so macOS permissions persist across rebuilds
chmod +x scripts/setup-local-cert.sh scripts/bundle.sh
./scripts/setup-local-cert.sh

# Build Release Daozai.app and launch
./scripts/bundle.sh --release --run
```

---

## Privacy & Zero-Surveillance Commitment

- All settings, todos, notes, and caches stay locally in `~/Library/Application Support/Daozai`.
- API keys, IMAP passwords, and QWeather keys are stored exclusively in the **macOS Keychain**; email bodies stay in memory only and are never written to disk; config backups strictly strip all secret references.
- **Zero microphone recording, zero camera capture, and zero screen-recording permission prompts.** Optional AI Translate / Polish sends text strictly after explicit manual user confirmation.

## License & Acknowledgments

- Original code licensed under the **[MIT License](LICENSE)**.
- Inspired by **[Renly1994/xiaotang-daozai](https://github.com/Renly1994/xiaotang-daozai)** (see [NOTICE](NOTICE)).
- Weather & lyrics powered by public Open-Meteo and LRCLIB APIs.
