# Deskset

**Native desktop widgets, Dynamic Island, Widget Studio, and a free Rainmeter skin engine for macOS.**

[![CI](https://github.com/jokyme/Deskset/actions/workflows/ci.yml/badge.svg)](https://github.com/jokyme/Deskset/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/jokyme/Deskset?include_prereleases&sort=semver)](https://github.com/jokyme/Deskset/releases)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-lightgrey)
![Apple silicon and Intel](https://img.shields.io/badge/Mac-Apple%20silicon%20%7C%20Intel-lightgrey)

[中文说明](README.zh-CN.md) · [Website](https://ideskset.com) · [Download (Releases)](https://github.com/jokyme/Deskset/releases) · [Changelog](CHANGELOG.md) · [Discussions](https://github.com/jokyme/Deskset/discussions)

![Deskset on macOS — native desktop widgets and Dynamic Island](docs/images/deskset-hero-en.jpg)

Deskset puts live, native widgets on your Mac's desktop — clocks, calendars, weather, system monitors, music controls, audio visualizers, to-dos, notes, launchers, AI usage quotas, and more — alongside a notch **Dynamic Island**, a built-in **Widget Studio**, and a permanently free **[Rainmeter](https://www.rainmeter.net) skin engine** that runs `.rmskin` and `.ini` skins natively on macOS.

Built with Swift, SwiftUI, and AppKit — zero WebViews, low idle CPU, and localized in 39 languages.

## Why "Deskset"

A *desk set* is the matched set of things on a writer's desk: a clock, a calendar, a pen stand, an inkwell — small objects you glance at while you work. Deskset brings that set to your Mac's desktop.

## Features

### Native Desktop Widgets — Glass & Minimal

Every built-in widget comes in **Small**, **Medium**, and **Large** sizes on a unified 16 pt snapping grid, with smooth folding size transitions, multi-display position memory, and two native macOS appearances:

- **Glass:** translucent native macOS cards that follow Light and Dark Mode automatically.
- **Minimal:** frameless typography and controls floating directly on your wallpaper.

Switch appearances globally for free, or mix Glass and Minimal per widget with Deskset Pro.

![Deskset Minimal frameless widgets on desktop wallpaper](docs/images/deskset-minimal-en.jpg)

![Deskset Edit Desktop mode with Light Glass widgets, 16 pt snapping grid, and alignment guides](docs/images/deskset-edit-desktop-en.jpg)

### Runs Rainmeter Skins — Free Forever

Bring `.rmskin` packages, `.zip` archives, `.ini` files, or skin folders over from Windows and run them natively on macOS (including Rainmeter 5.0 features):

- Meters (including SVG vector graphics and interactive inputs), measures, formulas, variables, bangs, mouse actions, file drag-and-drop, and embedded Lua 5.1.5 scripts.
- macOS-native implementations of popular plugins: `AudioLevel`, `NowPlaying` (Apple Music & Spotify), `WebParser`, `WiFiStatus`, `InputText`, `FileInfo`, `FolderInfo`, plus Mac hardware sensors (temperatures, fan speeds, power draw, CPU clocks — with automatic mapping for CoreTemp, SpeedFan, and MSI Afterburner skins).
- Browse both native Deskset widgets and Rainmeter skins side by side in the **Widget Library** (`⌘N`).

![Deskset Widget Library showing Deskset Engine and Rainmeter Engine side by side](docs/images/deskset-library-en.jpg)

<details>
<summary>View the bundled 23-skin Rainmeter Stationery Suite (Dark &amp; Light)</summary>

![Deskset Stationery Suite — 23 example Rainmeter skins in Dark and Light themes](docs/images/example-skins.jpg)

</details>

### Dynamic Island Around the Notch

Keep live controls and alerts tucked around the MacBook notch (or floating cleanly below the menu bar on non-notched displays):

- **Included free:** Apple Music & Spotify playback controls, native-style volume & brightness HUD, timely timer/calendar alerts, and a 3-item file shelf.
- **Hide in Full Screen (on by default):** automatically hides the Island during full-screen apps, videos, and games, pauses notch sensors, and hands volume/brightness keys back to macOS.
- **Deskset Pro:** persistent dual-wing live activities, quick toolbox (Focus, Calculator + FX, Clipboard, Quick Note, Mirror, Shortcuts), 24-item shelf, Translate on Copy, and local AI Agent status & interactive approvals (*Beta*, for Claude Code & Codex).

![Deskset Dynamic Island states: Media Controls, Focus Wings, Calendar Alerts, and Volume HUD](docs/images/deskset-island-en.jpg)

### Built-in Widget Studio & Custom `.deskpack` Widgets

Create your own native widgets or edit community `.deskpack` sources right inside Deskset (`⇧⌘N`):

- **Free forever for manual authoring:** TSX code editor with syntax highlighting, multi-locale files, real-time SwiftUI preview, hot reload, console diagnostics, and `.deskpack` export.
- **Sandboxed community runtime:** community and custom `.deskpack` widgets execute in isolated JavaScriptCore realms and render natively via SwiftUI.
- **Deskset Pro:** BYOK AI coding assistant, one-click AI Fix, and experimental Rainmeter-to-native AI conversion (*Pro Labs*).

![Deskset Widget Studio with TSX editor, file explorer, live preview, and options debugger](docs/images/deskset-studio-en.jpg)

### Free Forever vs. Deskset Pro

Deskset is free to download and includes a **14-day Pro trial with no credit card required**. When the trial ends, all free features, your Rainmeter skins, and your settings stay intact. See [ideskset.com](https://ideskset.com) for full details and pricing.

- **Free forever:**
  - Full Rainmeter skin engine (`.rmskin` / `.ini` / `.zip` / folders).
  - Core native desktop widgets (Clock, Calendar & Agenda, Weather, Tasks, Notes, System Monitor, Battery, Music, Audio Spectrum, Photos, Countdown, Launcher, Mail, Bluetooth, Shelf, Habits, Folder Peek, and offline Translate on macOS 15+).
  - Global Glass & Minimal appearance switching, single desktop layout, and desktop grid editing.
  - Core Dynamic Island (media controls, volume/brightness HUD, timely alerts, 3-item shelf, full-screen auto-hide).
  - Built-in Widget Studio manual TSX authoring, live preview, hot reload, and `.deskpack` export.
- **Deskset Pro (optional):**
  - 10 Pro widgets: Focus, Clipboard History (with optional AES-GCM encryption), Authenticator (TOTP), Synced Lyrics, White Noise, Caffeine, Calculator + FX, Typhoon, AI Usage (*Beta* — Claude, Codex, Gemini, Copilot, Cursor, Kimi Code, z.ai / GLM, OpenRouter), and Find Devices (*Labs*).
  - Per-widget Glass/Minimal mixing, multi-layouts & Smart Layouts with macOS Focus Filter sync, iCloud sync, and per-widget Touch ID lock.
  - Full Dynamic Island (persistent wings, quick toolbox, 24-item shelf, Translate on Copy, AI Agent approvals *Beta*).
  - Widget Studio BYOK AI coding assistant, one-click AI Fix, and Rainmeter-to-native AI conversion (*Labs*).

---

## Requirements

- **macOS 14 Sonoma or later** (Universal app for Apple silicon and Intel Macs).
- Audio Spectrum and Rainmeter `AudioLevel` require macOS 14.2+; offline Translate requires macOS 15+.
- **On-demand permissions:** Deskset only requests macOS permissions when you add a widget or skin that needs them (Calendar read-only, Mail inbox headers via Automation without reading message bodies, System Audio Recording for audio visualizers, Music/Spotify control, Bluetooth, or Location Services for Rainmeter Wi-Fi/weather skins).

## Install

With [Homebrew](https://brew.sh):

```bash
brew install --cask jokyme/tap/deskset
```

Or download the universal `.dmg` (`Deskset-X.Y.Z.dmg`) from [GitHub Releases](https://github.com/jokyme/Deskset/releases) or [ideskset.com](https://ideskset.com), open it, and drag **Deskset.app** into **Applications**.

- **Automatic updates:** Deskset updates in-app via Sparkle (**Settings › General** or **Check for Updates…**).
- **Upgrading from an earlier version:** Quit any running copy, drag `Deskset.app` into **Applications**, and move any legacy `Deskset Pro.app` to the Trash. Your existing Rainmeter skins, widgets, layouts, iCloud sync, and licences are preserved automatically.

## Security & Privacy

- **Community `.deskpack` widgets** run inside isolated JavaScriptCore realms without access to local files, Keychain, clipboard, mail, or TOTP secrets.
- **Rainmeter skins are programs:** they can run Lua scripts, fetch web pages, and execute commands. Only install Rainmeter skins from sources you trust. See [SECURITY.md](SECURITY.md) for details and vulnerability reporting.

## Limitations & Troubleshooting

- **Windows-only Rainmeter plugins (DLLs) and executables** cannot run on macOS. Affected skins still load, and **Compatibility Notes** list what is unsupported. Full details are in the [Compatibility Guide](docs/COMPATIBILITY.md).
- **Hardware sensors** (temperatures, fans, power, clocks) require no special permissions, but Apple does not document them; available readings vary by Mac model and are approximations.
- **Windows fonts** are substituted with similar macOS fonts, so text widths may differ slightly.
- **Missing data or denied permissions:** check **System Settings › Privacy & Security** (System Audio Recording, Automation, Calendars, Bluetooth, or Location Services) and re-enable Deskset.
- **Menu bar icon hidden:** reopen **Deskset** from **Applications** to bring back the window.
- **Need help?** Ask in [Discussions](https://github.com/jokyme/Deskset/discussions/categories/help) or open an issue on GitHub.

## Uninstall

Quit Deskset, then run `brew uninstall --cask deskset` (or move `Deskset.app` to the Trash). To also remove all app data and preferences, run:

```bash
brew uninstall --cask --zap deskset
```

Or manually delete `~/Library/Containers/com.deskset.pro`, `~/Library/Caches/com.deskset.pro`, and `~/Library/Preferences/com.deskset.pro.plist`.

## Build from source

Requires Xcode 26 (Swift 6.2) or later:

```bash
git clone https://github.com/jokyme/Deskset.git
cd Deskset
bash scripts/build-app.sh
open build/Deskset.app
```

For development setup, tests (`swift run DesksetSelfTest`), and architecture details, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Contributing

Contributions are welcome — please read [CONTRIBUTING.md](CONTRIBUTING.md) first, especially the **clean-room rule**.

To help translate Deskset into your language (no Git required), join us on [Weblate](https://hosted.weblate.org/projects/deskset/).

## License

Copyright © 2026 jokyme.

Deskset is free software under the [GNU General Public License v3](LICENSE). The example skins in `DefaultSkins` are MIT-licensed, so you can freely base your own skins on them. Optional Deskset Pro features are governed by the license terms at [ideskset.com](https://ideskset.com). Third-party notices: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Rainmeter weather skins use forecasts based on data from [MET Norway](https://api.met.no/) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)) and offline city data from [GeoNames](https://www.geonames.org/) (CC BY 4.0); see [docs/compat/weather.md](docs/compat/weather.md).

Deskset is an independent project and is not affiliated with or endorsed by Rainmeter. "Rainmeter" is a trademark of its respective owners and is used solely to describe compatibility. Deskset contains no Rainmeter code: it is a clean-room implementation written from Rainmeter's public documentation.
