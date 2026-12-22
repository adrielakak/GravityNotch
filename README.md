<p align="center"><img src="docs/assets/icon.png" alt="GravityNotch icon" width="96"></p>

<h1 align="center">GravityNotch</h1>

<p align="center">
  <b>Turn your MacBook notch into a Dynamic Island.</b><br>
  Free and open source. System HUDs that work on macOS 26 Tahoe and macOS 27 Golden Gate, a lock screen music player with synced lyrics,<br>
  live Claude Code / Codex / Antigravity agent tracking, and an interactive Notch Live Studio to customize everything.
</p>

<p align="center">
  <a href="https://github.com/adrielakak/GravityNotch/releases/latest"><img src="https://img.shields.io/github/v/release/adrielakak/GravityNotch?label=release&color=1219ed" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-131569?logo=apple" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-SwiftUI-3a4ca2?logo=swift&logoColor=white" alt="Swift / SwiftUI">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/adrielakak/GravityNotch?color=0b10b8" alt="GPL-3.0 license"></a>
</p>

<p align="center">
  <a href="https://github.com/adrielakak/GravityNotch/releases/latest/download/GravityNotch.dmg"><b>⬇️ Download the DMG</b></a>
  &nbsp;·&nbsp;
  <a href="https://adrielakak.github.io/GravityNotch/"><b>🌐 Website & demos</b></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/adrielakak/GravityNotch/issues?q=is%3Aissue+is%3Aopen+label%3A%22good+first+issue%22"><b>🤝 Good first issues</b></a>
</p>

<p align="center">
  <img src="docs/assets/readme-demo.gif" alt="GravityNotch demo: music player with Playing Next queue, volume and brightness HUDs, and the live Claude Code agents tab" width="100%">
</p>

> **Credits (GPL-3.0)**: GravityNotch is an enhanced fork of [TheBoredTeam/boring.notch](https://github.com/TheBoredTeam/boring.notch), distributed under the [GNU General Public License v3.0](LICENSE). All credit for the original architecture and codebase goes to the *Boring Notch* authors.

---

## ⬇️ Download for macOS

**[Download GravityNotch.dmg](https://github.com/adrielakak/GravityNotch/releases/latest/download/GravityNotch.dmg)** (macOS 14 Sonoma or later · Apple Silicon and Intel)

Or install with [Homebrew](https://brew.sh), launch the app once, then follow steps 2 and 3 below:

```bash
brew install --cask adrielakak/tap/gravitynotch
```

1. Open `GravityNotch.dmg`, drag **GravityNotch** into the **Applications** folder, launch it once, and dismiss the macOS warning (**Done**).
2. Open **System Settings > Privacy & Security**, scroll **all the way down** to the **Security** section, click **Open Anyway**, and confirm.
3. Follow the startup guide to grant **Accessibility** permission (required to display volume and brightness HUDs in the notch). On macOS 27 this permission is called **Device Control and Data Access**.

If **Open Anyway** does not appear, run this command in Terminal and reopen the app:

```bash
xattr -cr /Applications/GravityNotch.app
```

Curious about a feature, a permission or what goes over the network? Everything is explained in the [documentation](https://adrielakak.github.io/GravityNotch/docs.html).

All releases are available on the [Releases](https://github.com/adrielakak/GravityNotch/releases) page. Starting with **v1.2.6**, built-in Sparkle updates check and install new versions automatically from GitHub.

---

## ✨ What's New in GravityNotch

### 1. ✨ Notch Live Studio & Complete Customization (New in 1.8)
- **Interactive 1:1 WYSIWYG Settings**: redesigned from 10 tabs down to **5 clear tabs** (*Studio*, *Media*, *Modules*, *General*, *Advanced*) with a live **Open / Closed / HUD** notch preview right inside Settings.
- **Direct drag-and-drop**: reorder tabs, right-side header tools (Camera, OCR, Caffeine, Timer, Settings, Battery), and all 6 music player buttons straight on the preview, click `×` to hide any item, or restore it in one click.
- **1-click Themes & Custom Notch Colors**: choose from **Pure OLED**, **Liquid Rim**, **Accent Glow**, and **Music Sync**, pick a custom accent color, rim style, or full custom notch surface tint that follows seamlessly across the notch, calendar, HUD, Shelf, Clips, and Playing Next.

### 2. 🔒 Lock Screen Media Player & Synced Lyrics (`SkyLightWindow`)
- **Frosted glass lock screen panel**, rendered above the macOS lock screen via `SkyLight`.
- **Full playback controls**: interactive scrub bar, previous/restart track, play/pause, next track, and `CoreAudio` output switcher.
- **Live synced lyrics**: dimmed previous line, glowing active line, and next line via LRCLIB (with automatic cleanup of `(Slowed)` / `(Remix)` suffixes) or embedded Apple Music lyrics. Click any line to jump to that timestamp.
- **Full screen lyrics layout** (new in 1.3): the player on the left and the lyrics on the right, like Apple Music. The active line lights up word by word, the other lines blur with their distance, the list scrolls like a wave, and animated dots fill the instrumental breaks. Without lyrics the player moves to the center; a button hides or shows the lyrics. Each layout keeps its own position settings.
- **Choice of lyrics source** (new in 1.3): LRCLIB, free and open source, for everyone (the default), or **Apple Music**, which gives the exact lyrics and timing of the Music app, syllable by syllable. Apple Music needs a subscription and a one-time sign in, falls back to LRCLIB for songs outside its catalog, and relies on the Apple Music web player, so it may stop working if Apple changes it.
- **Animated artwork wallpaper (Apple Music only)**: when a track has Apple Music motion artwork, it fills the lock screen automatically on lock (cached locally per album to avoid flicker across tracks). Static artwork enlarges cleanly inside the player on tap.
- **AutoMix transitions & 6-bar real-time audio spectrogram**: detects Apple Music AutoMix blends (interlocking rings + centered `Mixing…` badge + flicker-free cover crossfade), and includes an Apple-style 6-bar Canvas FFT audio visualizer (bass left to treble right, strictly flat during silence) powered by CoreAudio Process Tap (`macOS 14.2+`, System Audio Recording Only permission, zero screen access).
- **Smart idle hiding**: automatically stays hidden when no music is loaded or the player app has quit, while remaining visible whenever a track is paused.
- Optional ambient glow and per-feature toggles in Preferences.

### 3. 🎵 Playing Next (Interactive Queue)
- **`music.note.list`** button built directly into the music player controls.
- Seamless toggle in the **Home** tab between your **Calendar** and the **Playing Next** queue.
- **Miniature album artwork** prefetched in the background for every upcoming track, plus automatic background opening of Apple Music's queue panel when hidden (with a fallback **Show in Music** button).
- Click any upcoming track to play it immediately, or use **`arrow.up.to.line`** to promote it to the top of the queue.
- Also works when streaming from the Apple Music catalog and warns when Shuffle hides the actual order.

### 4. 🔆 System HUDs for macOS Tahoe & Golden Gate
- Replaces the macOS system HUDs (Volume, Display Brightness, Keyboard Backlight, and **Caps Lock HUD**) with smooth animations inside the notch.
- Compatible with **macOS 26 Tahoe** and **macOS 27 Golden Gate**: intercepts hardware media keys via `.cghidEventTap`, `.cgSessionEventTap`, and `.cgAnnotatedSessionEventTap` on a `.userInteractive` queue, reading `CGEvent` fields (`99` and `149`) with zero latency or duplicate system popups.

### 5. 🔍 Text Capture (Screen OCR) & Element Capture
- **`text.viewfinder`** button in the notch header:
  - **Left-click**: select any region of the screen and extract text straight to your clipboard via Apple Vision (`VNRecognizeTextRequest`).
  - **Right-click**: capture a region or window/element directly into the **Shelf**.

### 6. 📋 `Clips` Tab (Clipboard History Manager)
- Live monitoring of `NSPasteboard.general` (text, links, files, and hex color codes with live color swatches).
- Instant search, pinning, one-click copy, and send-to-Shelf actions.

### 7. ✨ `Agents` Tab (Claude Code, Codex CLI & Antigravity Live Tracking)
- Real-time local monitoring of AI coding agent sessions from their transcripts (`~/.claude/projects`, `~/.codex/sessions`, `~/.gemini/antigravity`):
  - **Context / Quota** gauge (`input_tokens + cache_read_tokens`), **Cache Hit %**, generated tokens (`output_tokens`), and step counter (`Step #`).
  - **Live timeline with real durations**: the running step (`▶`) ticks live every second (`0s, 1s, 2s…`), completed steps (`✓`) freeze at their actual execution duration (`<1s`, `35s`…), and consecutive identical calls collapse cleanly with a `×N` badge.
  - **Clickable files & live diffs**: per-file green/red line diff bar (for Claude Code, subagents, Bash edits, and Antigravity) plus terminal deletion alerts; click any file in the timeline or focus card to open it straight in your IDE (Antigravity IDE, VS Code, Cursor, Windsurf, Xcode) or default viewer, or `⌥`-click to reveal it in Finder.
  - **Animated pixel mascots** reflecting each agent's live state (working, waiting, idle).
- **Instant stop & abort detection**: clears the notch ring immediately when you stop an agent or hit an error/quota limit, keeps sessions active during long-running commands (up to 10 min mid-turn), and returns to the live session automatically 2 min after manual selection.
- **Live Activity** on the closed notch plus a status bubble that raises the exact open project window on click.

### 8. ☕ Caffeine, ⏱️ Timer, 🎧 AirPods & ⚡ Shelf Quick Actions
- **Timer & Caffeine**: sliding-ruler countdown timer with pause/stop/alarm, and **Caffeine (`IOKit` Power Assertion)** from 5 min to 8 h or indefinitely directly from the balanced notch header.
- **AirPods Live Activity & System Notifications**: AirPods battery ring with left/right/case hover detail, one-click **Audio Output Switcher (`CoreAudio`)**, and Dynamic Island banners for Focus modes, Universal Clipboard, keyboard layout changes, and low AirPods battery.
- **Shelf Quick Actions**: **OCR** on dropped images, **ZIP** compression, **PNG** conversion, background removal (**BG** via `VNGenerateForegroundInstanceMaskRequest`), and instant file sharing via **`0x0.st`**.
- **Scroll-safe gestures**: scrolling inside Playing Next, Clips, Agents, or Shelf never accidentally triggers trackpad close-notch gestures.

---

## 🛠️ Building from Source

### Requirements
- macOS 14 Sonoma, macOS 15 Sequoia, macOS 26 Tahoe, or **macOS 27 Golden Gate**
- Xcode 16+

### Build

```bash
xcodebuild -project boringNotch.xcodeproj -scheme boringNotch -configuration Debug \
  CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM="" build
```

If `xcodebuild` reports that Command Line Tools are selected instead of Xcode, prefix the command with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

### Package a Release DMG & Update Appcast

```bash
./Configuration/dmg/build_release_dmg.sh
```

This builds the Release target, packages `build/GravityNotch.dmg`, signs it with Sparkle EdDSA, and updates [`docs/appcast.xml`](docs/appcast.xml).

---

## 🌐 Website

The project landing page lives in [`docs/`](docs/) (static HTML/CSS/JS served via GitHub Pages): [adrielakak.github.io/GravityNotch](https://adrielakak.github.io/GravityNotch/).

---

## 🤝 Contributing & Roadmap

- See [`ROADMAP.md`](ROADMAP.md) for upcoming Live Activities, planned bugfix batches, and feature ideas.
- Contributions are welcome, from first-timers too. Start with an issue labeled [`good first issue`](https://github.com/adrielakak/GravityNotch/issues?q=is%3Aissue+is%3Aopen+label%3A%22good+first+issue%22), and read [`CONTRIBUTING.md`](CONTRIBUTING.md) before opening a pull request (it explains one Xcode project quirk that will save you time).

---

## 📄 License & Acknowledgments

- Distributed under the **GNU General Public License v3.0**, see [`LICENSE`](LICENSE).
- Forked from [TheBoredTeam/boring.notch](https://github.com/TheBoredTeam/boring.notch).
