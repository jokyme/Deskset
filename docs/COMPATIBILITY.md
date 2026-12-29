# Deskset compatibility guide: how Rainmeter skins behave on a Mac

Deskset runs Rainmeter skins (`.ini`, `.rmskin`) natively on macOS. Most skins work without changes, but a Mac is
not Windows. This document lists **every place where a skin behaves differently on Deskset than in Rainmeter on
Windows**, why, and what a skin author or user can do about it.

It is compiled from the per-area notes in [`docs/compat/`](compat/) (engine, Lua, plugins, audio, media and UI,
weather, installer, app) and from a re-test of 15 real skin packages (see
[Real-world test results](#12-real-world-test-results)). Everything is based on the public Rainmeter manual
(<https://docs.rainmeter.net/manual/>), public plugin READMEs, and observation of how skins behave. Deskset is an
independent clean-room implementation and does not contain Rainmeter code. The document describes Deskset as of
2026-09-27, with the Layouts entries updated on 2026-10-19; those updates have not been compared on a Windows desktop.

**Contents**

1. [How to read this document](#1-how-to-read-this-document)
2. [Support at a glance](#2-support-at-a-glance)
3. [The differences you are most likely to notice](#3-the-differences-you-are-most-likely-to-notice)
4. [macOS permissions](#4-macos-permissions)
5. [Plugin support matrix](#5-plugin-support-matrix)
6. [Engine: skins, meters, measures, drawing](#6-engine-skins-meters-measures-drawing)
7. [App, windows and bangs](#7-app-windows-and-bangs)
8. [Lua scripting](#8-lua-scripting)
9. [Bundled plugins (core)](#9-bundled-plugins-core)
10. [Audio, media, network and UI plugins](#10-audio-media-network-and-ui-plugins)
11. [WebParser and the skin installer](#11-webparser-and-the-skin-installer)
12. [Real-world test results](#12-real-world-test-results)
13. [Known gaps and what is planned](#13-known-gaps-and-what-is-planned)
14. [Sources and method](#14-sources-and-method)

A Simplified Chinese version of this document is in [`COMPATIBILITY.zh-CN.md`](COMPATIBILITY.zh-CN.md).

---

## 1. How to read this document

Every entry has the same five parts:

- **Windows** — what Rainmeter does, as documented in the manual (or observed in skins that are known to work).
- **Mac** — what Deskset does.
- **Why** — the macOS limitation, missing API, permission or judgment call behind the difference.
- **Skin impact** — what you will notice, and a workaround when there is one.
- **Status** — one of:

| Status | Meaning |
| --- | --- |
| **identical** | Works as the manual describes. Deskset may also accept a few things Rainmeter rejects ("leniencies"). |
| **emulated** | Same purpose and options, rebuilt on macOS equivalents. Numbers, wording or timing can differ in details. |
| **partial** | Some options or values work; the entry says which ones do not. |
| **not supported** | Has no effect. Values read `0` / empty, and the skin's *Compatibility Notes* (menu and Manage window) say so. A skin never crashes because of it. |
| **Mac-only** | Has no Rainmeter counterpart: a Deskset-specific safety limit or UI feature, or a Deskset extension a skin can use — options starting with `Mac`, `#MAC…#` variables, `sf:` images, the system font designs, `Plugin=MacSensors` and the weather plugins `Plugin=MacWeather` / `Plugin=MacSun` ([§6.8](#68-deskset-extensions)). |

"Judgment call" marks places where the manual is silent and Deskset had to choose a behaviour.

Where a skin is named as evidence, it is a third-party skin that was tested locally only; no third-party skin is
shipped with Deskset.

---

## 2. Support at a glance

| Area | Overall | What works | What does not (or differs most) |
| --- | --- | --- | --- |
| Skin files, variables, formulas, bangs | identical / emulated | INI rules, `@Include`, `@Inherit`, `SyntaxVersion`, `#Var#` / section variables, `%Env%` / `[%Env]`, `[$Skin…]` / `[$Display…]`, bracketed and unbracketed formulas, compound skin and section groups, `!SetOption` (2- and 3-arg), target-first `!Skin:` bangs, matching-section namespace commands and `!SendKey` | Exotic PCRE regex features; ambiguous combinations of omitted namespace arguments |
| Layout and text | emulated | `r`/`R` positions, StringAlign (including `Justify`), window sizing, inline options, fonts in `@Resources\Fonts` | Microsoft fonts are substituted; text can be a pixel wider or narrower |
| Meters (String, Image, Bar, Bitmap, Button, Line, Histogram, Roundline, Rotator, Shape, SVG, TextEdit) | emulated | All documented 4.x and 5.0 meter types and options | Font, image-processing and rendering differences described below |
| System measures (CPU, memory, network, disk, time, uptime, SysInfo, Process, battery, DragDrop) | emulated | All of them, mapped to macOS data, plus 5.0 `NumberConversionFormat=Locale` and the new `TimeStampFormat` codes | Drive letters all mean the startup disk; Windows adapter names fall back to the active interface |
| Registry | emulated (a fixed set) | Windows version, CPU / GPU name, core count, user folders, the wallpaper | Every other registry value reads `0` / empty |
| Lua (`Measure=Script`, inline Lua) | identical | Lua 5.1, the whole SKIN / SELF / Measure / Meter API, and Rainmeter 5.0 Unicode `string.uc*` / `SetOption` / `ReadTextFile` / `WriteTextFile` additions | `os.execute` only opens files and URLs; a few unsafe functions are removed |
| Rainmeter's bundled plugins | emulated | Every one except two (six of them partly): ActionTimer, AudioLevel, NowPlaying, InputText, RunCommand, UsageMonitor, CoreTemp and SpeedFan (real temperatures, fans, clocks and power), … | WindowMessage and VirtualDesktops have no macOS counterpart |
| Weather and sun (Deskset's own plugins) | Mac-only | `Plugin=MacWeather` (MET Norway forecasts for any place), `Plugin=MacSun` (sun and moon, offline), weather icons as SF Symbols | Windows weather skins scraping dead services stay empty; skins using the new plugins work only on Deskset |
| Popular third-party plugins | 10 emulated or partial | WebNowPlaying, FrostedGlass, Chameleon, IsFullScreen, GetActiveTitle, SysColor, AppVolume, Mouse, Slider, MSI Afterburner | Any other Windows DLL (PowershellRM, ActiveNet, HWiNFO, …) |
| Installer | emulated | `.rmskin`, legacy Rainstaller packages, plain ZIPs, extracted folders, download ZIPs that wrap a `.rmskin`; fonts | `.rar` / `.7z`; Windows plugins and add-on programs are never installed; layout wallpaper and Windows parity limits are described in [Layouts](compat/layouts.md) |
| Windows and window settings | emulated | Dragging, snapping, click-through, transparency, smooth fades, 10–500% zoom and its menu/Manage controls, default/forced zoom, Control-Option selection and DragGroup, selected-skin flag lock, visible/invisible `Update` rates (with display occlusion), `OnVisibilityChangeAction`, `OnDisplayMetricsChangeAction`, `UITheme` (`0`/`1`/`2`), Settings reorganization, Debug (5 tabs) and `Reset statistics` in Debug → Network, all position bangs | macOS window levels and point-based geometry; ⌘ for ordinary drag override; `Game mode`, CLI `[!Launch][!Bang]...` and `Crashes\` dumps remain excluded; Windows desktop comparison pending |

---

## 3. The differences you are most likely to notice

1. **Temperatures, fans, clocks and power are Mac readings, one update late.** Deskset reads the Mac's sensors for
   CoreTemp, SpeedFan and MSI Afterburner skins (and its own `Plugin=MacSensors`), without special permissions. Apple
   documents none of them, so the values are close approximations: on Apple silicon a core's temperature is its
   cluster's, the first update after a skin loads shows 0, and HWiNFO skins still read nothing.
2. **Drive letters (`C:`, `D:`, …) all show the startup disk.** Use `Drive=/Volumes/Name` for other volumes.
3. **Windows-only plugin DLLs do nothing** unless Deskset reimplements them (see the [matrix](#5-plugin-support-matrix)).
   Their parts of a skin stay empty; the skin keeps working.
4. **Music skins show Music.app or Spotify**, whatever player the skin was written for (WMP, foobar2000, AIMP,
   iTunes…), and whichever of them is playing.
5. **macOS asks for permission** the first time a skin needs system audio, the microphone, a player, Wi-Fi names
   or protected folders ([table](#4-macos-permissions)).
6. **Fonts:** Microsoft fonts (Segoe UI, Calibri, Consolas…) are replaced by close Mac fonts, so text may be
   slightly wider or narrower. Fonts shipped in the skin's `@Resources\Fonts` work as on Windows, and the installer
   also installs fonts that a package keeps next to its skins (a step Windows users do by hand).
7. **Commands that start Windows programs** (`.exe`, PowerShell, `cmd` built-ins, `wmic`) are not run. Portable
   and Mac command lines (`curl`, `date`, `open`) work in RunCommand; URLs and files open normally.
8. **Skin windows sit on the desktop by default** (Rainmeter's "On Desktop" level) and use macOS window levels.
9. **Old skins install directly:** legacy Rainstaller packages and plain ZIPs that Rainmeter 4 refuses are
   accepted, and fonts they carry are installed into the skin.
10. **Layouts can be saved and applied**, including installed layouts and `!LoadLayout`; macOS wallpaper mapping
    and unverified Windows details are documented in [Layouts](compat/layouts.md).
11. **⌘ replaces Ctrl**: ⌘-drag moves any skin, and Control-click (the Mac's right click) opens the skin menu.

---

## 4. macOS permissions

Nothing is asked until a *loaded skin in the app* needs it. Previews, `--render` and the Manage window's
compatibility check never trigger a prompt. Deskset never asks for Accessibility (it uses it only if you have granted
it), and asks for Screen Recording only for audio visualizers on macOS 13 – 14.1.

| Feature (skin option) | macOS permission | When it is asked | If you refuse |
| --- | --- | --- | --- |
| AudioLevel `Port=Output` (visualizers), macOS 14.2+ | System Audio Recording ("Screen & System Audio Recording" → "System Audio Recording Only"); the purple indicator shows only while another app plays sound | First time another app plays sound while a visualizer skin runs | macOS delivers silence: levels read 0. If a visualizer stays silent for about 20 s while the same app plays sound, `MacPermission` reads 1 (Deskset extension) and the skin gets a compatibility note pointing to the permission |
| AudioLevel `Port=Output`, macOS 13 – 14.1 | Screen Recording, then restart Deskset | First time a visualizer skin runs | Levels 0, `DeviceStatus` 0, `MacPermission` 1, one log line |
| AudioLevel `Port=Input` | Microphone (orange indicator while capturing) | First time an input-level skin runs | Levels 0, `DeviceStatus` 0, `MacPermission` 1, one log line. Tried again every 10 s, so allowing it later works without a restart |
| AppVolume `NumberType=Peak`, AppVolume mute | System Audio Recording | First peak / mute use | Peak 0; mute has no effect |
| NowPlaying, iTunes, WebNowPlaying data and commands; MediaKey track keys without Accessibility | Automation → Music / Spotify | First poll of a *running* player, or first command sent to it | The player looks closed; commands do nothing; `PlayerType=MacPermission` tells a skin (Deskset extension). Re-checked every 30 s, so granting it later works without a restart |
| WiFiStatus `SSID`, `LIST` | Location Services (macOS shares Wi-Fi names only with such apps) | First time a skin with an SSID / LIST measure loads | SSID is empty and the list is empty; quality, rates and security still work |
| MacWeather / MacSun `Location=auto` (Deskset extension) | Location Services (reduced accuracy; rounded to about 1 km, kept in memory only) | First time a skin with `Location=auto` runs in a skin window | `Status` 5 and a note; use a place name instead |
| RecycleManager `EmptyBin` / `EmptyBinSilent`, FileView `Properties` | Automation → Finder | First use | Nothing is emptied / no Get Info window |
| RecycleManager `RecycleType=Size` | Full Disk Access (no prompt; set it in System Settings → Privacy & Security) | — | Size reads 0; a compatibility note and the log say where to grant it. `Count` needs no permission |
| Any skin file in Desktop, Documents, Downloads, removable or network volumes (Quote, FolderInfo, FileView, Lua `io`, images and other files a skin names) | Files and Folders | First access to that folder | Empty values, missing images; Lua's `io.open` returns nil and an error. Chameleon `Type=Desktop` never reads a wallpaper kept there, so it never asks (its fallback colors instead) |
| MediaKey as real media-key events (volume HUD, any player) | Accessibility (never requested) | — | Track keys go to Music / Spotify through Automation; volume keys change the volume directly (no HUD) |
| GetActiveTitle window titles | Accessibility, or Screen Recording (never requested) | — | The frontmost app's name instead of the window title |
| WebParser or Ping reaching a device on your local network | Local Network | First such request | The request fails |

Win7Audio (volume, mute, output device), SysColor, IsFullScreen, Chameleon, CPU / memory / network / disk measures
and Slider's clicks anywhere on the screen (mouse events only; keys are never watched) need no permission. A refused permission (microphone, Screen Recording, System Audio Recording, Location, Automation,
Full Disk Access for the Trash size) and a MediaKey track key sent without Accessibility also show up in the skin's
*Compatibility Notes*, so users can see why a skin stays empty and where to fix it. Such a note goes away by itself
once it no longer applies: when the permission is granted later (Deskset notices within 30 seconds; Screen Recording
on macOS 13 – 14.1, and Full Disk Access when System Settings offers to quit and reopen Deskset, take effect only after
that restart) or, for the silent-visualizer note, as soon as sound arrives.

---

## 5. Plugin support matrix

`Plugin=Name`, `Name.dll` and `Plugins\Name.dll` are all accepted, in any case. Measures that "were previously a
plugin" (SysInfo, Process, WebParser, RecycleManager, MediaKey, NowPlaying, WiFiStatus) work in both forms. The
matrix covers every plugin on the manual's Plugins page (the deprecated ones included) and every `Plugin=` value used
by the 15 tested packages.

### Plugins and plugin-like measures bundled with Rainmeter

| Plugin / measure | Status | Notes |
| --- | --- | --- |
| ActionTimer | identical | Lists, Wait, Repeat, Execute, Stop (`!ActionTimer:Execute/Stop` too); drift-free timing on the main run loop |
| AdvancedCPU (deprecated) | emulated | Per-process CPU time in Windows' 100 ns units; other users' processes are summed as one process named `System` |
| AudioLevel | emulated | Core Audio process tap (system audio, only while another app plays sound) or input device; RMS, Peak, FFT, Bands; `OnAudioStartAction` / `OnAudioEndAction`; missed playback notifications are checked once a second, listeners rebuilt after sleep; permission changes are watched from the first tap; `Type=MacPermission` tells a missing permission |
| CoreTemp | emulated | Temperatures, clocks, power and voltage from the Mac's sensors (a core's temperature is its cluster's on Apple silicon); nominal TjMax; `Tdp` 0; see [§9.3](#93-hardware-sensors-coretemp-speedfan-msi-afterburner-macsensors) |
| DragDrop | emulated | `Action=None\|Move\|Copy\|Shortcut\|Delete` (legacy `Path` accepted), `Path`, `OverrideExisting` (`ReplaceIfExists`), `Bounds`, parent options, multiple files, drag actions (`OnDropAction`/`OnDroppedAction`, `OnOverAction` 20 ms timer, folder `$Type$=folder`, screen `$MouseX$`/`$MouseY$`, `[$File]`); shortcuts are symbolic links and Delete uses the macOS Trash |
| FileView | partial | Finder-like listing and icons; `ContextMenu` can only reveal the item in Finder |
| FolderInfo | emulated | Background scans; Mac hidden / system files |
| InputText | emulated | Native text field in a non-activating panel; works even on Stay Topmost skins |
| iTunes (deprecated `iTunesPlugin`) | identical | Reads and controls Music.app (or Spotify) |
| MediaKey | emulated | Real media keys with Accessibility; otherwise player commands and direct volume changes; `Stop` goes to the player |
| NowPlaying | emulated | Music.app and Spotify for every `PlayerName` (5.0 `PlayerName=Windows` included); "whichever is playing" rule; `!NowPlaying:…` bangs |
| PerfMon (deprecated) | partial | Common counters mapped to Darwin data; others read 0 |
| Ping (`PingPlugin`) | identical | Unprivileged ICMP echo on a background thread |
| PowerPlugin | emulated | Battery status; `Percent` 100 / `ACLine` 1 on Macs without a battery; `Hz` / `MHz` = the current CPU clock on Apple silicon |
| Process | emulated | Mac process names (`.exe` dropped from ProcessName) |
| QuotePlugin | identical | Random line of a file or random file of a folder; Windows paths mapped to Mac folders |
| RecycleManager | partial | The Trash (the old `Drives=` is ignored): `Count` works; `Size` needs Full Disk Access; emptying goes through Finder (`!RecycleManager:…` bangs too) |
| Registry (measure) | emulated | A fixed set of machine facts answered with macOS values; everything else 0 / empty |
| ResMon | partial | `Handle` = open file descriptors; GDI / USER / Window read 0 |
| RunCommand | partial | Runs through `/bin/sh` (`!RunCommand:Run/Close/Kill` too); Windows-only command lines fail with error 103 before anything starts |
| Script (Lua) | identical | Lua 5.1.5, full SKIN API and Rainmeter 5.0 additions; see [§8](#8-lua-scripting) |
| SpeedFan | emulated | The Mac's temperatures, fans and voltages in a fixed order (0 CPU, 1 GPU, 2 chip, 3 battery, 4 SSD…) |
| SysInfo | emulated | Mac answers for OS, user, screens, network adapters; a few Windows-only types read 0 / empty |
| UsageMonitor | partial | CPU, RAM, IO per process, per-core load, memory, paging, network, disks, CPU temperature, whole-GPU usage; per-process GPU and exotic counters 0 |
| VirtualDesktops (older Rainmeter versions; not in the current manual) | not supported | One desktop is reported; commands ignored (macOS Spaces have no public API) |
| WebParser | identical | PCRE patterns translated to ICU; 5.0 `JsonPointer` and `!WebParser:Refetch` / `:ClearResults`; see [§11](#11-webparser-and-the-skin-installer) |
| WiFiStatus | emulated | CoreWLAN; SSID / LIST need Location Services; RXRate equals TXRate |
| Win7AudioPlugin | emulated | Default output device volume, mute, device switching (`!Audio:…` bangs too); no permission |
| WindowMessage | not supported | macOS has no window messages; value 0, commands ignored |

### Popular third-party plugins

| Plugin | Status | Notes |
| --- | --- | --- |
| AppVolume | partial | App list and peaks (macOS 14.2+); per-app mute via a muted tap; per-app volume cannot be changed on macOS |
| Chameleon | emulated | Colors from the wallpaper or an image file with Deskset's own clustering (similar in spirit, not identical) |
| FrostedGlass | emulated | macOS vibrancy (NSVisualEffectView) behind the skin; not visible in `--render` images |
| GetActiveTitle | partial | Window title only with Accessibility / Screen Recording, else the app name |
| IsFullScreen | partial | Full-screen detection works; the process name is a Mac app name (`Safari`), never `chrome.exe` |
| MSI Afterburner (`MSIAfterburner`) | emulated | GPU temperature, usage, clock and memory (unified memory on Apple silicon), fan speed as % of the fastest fan's maximum; `Memory clock` 0 on Apple silicon; see §9.3 |
| Mouse | emulated | Actions on mouse input anywhere on the skin (drag sliders); a press is followed outside the skin until its release; RequireDragging Start / Stop and `!Mouse:StartCapture` / `!Mouse:StopCapture` overlay capture (`CaptureOverlayColor`, `CaptureOverlayCursorName`); see §9.8 |
| Slider (the Mouse plugin's version 2) | emulated | ClickAction, DragAction, HoldAction, ReleaseAction and MoveAction for the left, right or middle button, on the skin and anywhere else on the screen (no permission needed); see §9.9 |
| SysColor | emulated | Windows color slots mapped to macOS semantic colors (accent, highlight, window, text…) |
| WebNowPlaying | partial | Shows Music / Spotify; the browser extension (web players) is not supported |
| Any other Windows plugin DLL (e.g. PowershellRM, ActiveNet, HWiNFO) | not supported | Value 0 / empty, a compatibility note, the rest of the skin keeps working |

### Deskset's own plugins

| Plugin | Status | Notes |
| --- | --- | --- |
| MacSensors | Mac-only | Any hardware sensor by key (`Sensor=cpu`, `gpu`, `fan.1`, `power.system`, `frequency.cpu.performance`, `battery.health`…), with units and ranges; `!CommandMeasure … List`; see §9.3 |
| MacWeather | Mac-only | Forecasts from MET Norway (free, any place, 9 days): now, hours, days, icons as SF Symbols, sun times; places looked up offline; see [§10.8](#108-weather-and-sun-deskset-extensions) |
| MacSun | Mac-only | Sunrise, sunset, twilights, golden hour, day length, sun position, moon phase; worked out on the Mac; see §10.8 |

The installer lists the DLLs a package contains and warns that skins using unsupported ones will show missing
values.

---

## 6. Engine: skins, meters, measures, drawing

In short: skin files, variables, formulas and bangs follow the manual. Layout matches Windows at 100 % scaling.
The differences come from macOS itself (points instead of pixels, other fonts, no drive letters, no registry)
and from judgment calls where the manual is silent. Detailed notes: [`compat/engine.md`](compat/engine.md).

#### Inherited plugin selection (Rainmeter 5.0 RC1)
- **Windows:** [`@Inherit`](https://docs-v5.rainmeter.net/manual/skins/inherit/) also applies to `Plugin`;
  `Measure`, `Meter` and the inheritance directive itself cannot be inherited.
- **Mac:** plugin selection now uses the child's value, then later parents, with child-context variables and the
  existing empty-value fallback. Legacy direct `Plugin` declarations and aliases are unchanged.
- **Skin impact:** shared plugin templates work without copying `Plugin` into every measure. Refresh after upgrading;
  no skin edits are needed. Dynamic reads do not replace a loaded plugin; source changes request a reload.
- **Status:** emulated; Windows runtime comparison is pending. See [scope and lifecycle](compat/engine.md#inherited-plugin-selection).

### 6.1 Layout and window size

#### Coordinates and units
- **Windows:** X, Y, W, H and font sizes are screen pixels at 96 DPI.
- **Mac:** one skin pixel is one macOS point. On a Retina screen everything is drawn at 2× (sharper, same layout).
  `#SCREENAREAWIDTH#`, `#WORKAREA…#` and SysInfo screen values are in points too.
- **Why:** macOS lays windows out in points; this keeps a skin the physical size it has on a typical Windows desktop.
- **Skin impact:** layouts match. Bitmaps are shown one image pixel per point, so low-resolution images look as
  soft as on a 100 % Windows display.
- **Status:** emulated

#### A skin whose size is not a whole number of pixels
- **Windows:** X, Y, W and H are pixels and a skin window is a whole number of pixels; the skin is shown pixel for
  pixel.
- **Mac:** meter sizes and positions can be fractions of a point, and so can a skin's size. The skin is drawn into
  whole pixels from the window's top-left corner and shown pixel for pixel; the last fraction of a point to the right
  and below stays transparent. Until 2026-09-28 the picture was stretched over the exact fractional size, by less
  than a pixel, which softened one-pixel lines.
- **Why:** the skin's frames are shown in a layer of their own that always has the frame's size.
- **Skin impact:** such skins (a half point at 1×, a quarter point at 2×) look sharper at their edges; nothing moves.
- **Status:** identical (a difference from earlier Deskset builds, not from Windows)

#### Relative positions (`r` / `R`) after aligned String and Bitmap meters
- **Windows:** `r` is relative to the previous meter's top/left edge, `R` to its bottom/right edge; StringAlign "is
  always based on the value of X or Y". Skins that work (eClock's long shadow, EasyInfo's LED digits, FluentDash11's
  settings rows) show that the next meter is placed from the aligned meter's *anchor* (its X / Y option).
- **Mac:** the same. `[Meter:X]` / `[Meter:Y]` still report the moved ("real") box, as the Section Variables page
  says. BitmapAlign follows the same rule (judgment call). A hidden meter has no size and is never moved.
- **Why:** the manual's anchor rule plus the authors' screenshots.
- **Skin impact:** right- and center-aligned stacks, shadows and label / value rows line up as on Windows.
- **Status:** identical

#### When the window size is computed
- **Windows:** with `DynamicWindowSize=1` the window is resized on every update; otherwise its size is fixed when
  the skin loads.
- **Mac:** without DynamicWindowSize the size is computed once, at the end of the first update, from every visible
  meter (content meters of a Container do not count) and the `BackgroundMode=0` image. A `!Redraw` run by a
  measure during the first update does not size the window early. `SkinWidth` / `SkinHeight` override the size.
- **Why:** as documented.
- **Skin impact:** a skin whose text grows after loading and that has neither DynamicWindowSize nor a fixed `W` is
  cut off, exactly as in Rainmeter. Example: a CPU text that loads as "CPU: 8%" and later shows "CPU: 21%".
  Add `DynamicWindowSize=1` or a `W`.
- **Status:** identical

#### Meter geometry before the first update
- **Windows:** not documented. The Lua main chunk runs "during the initialization phase of the skin" and
  Initialize() "during the first update cycle"; `Meter:GetX()` / `GetW()` are the meter's real position and size.
- **Mac:** meters are laid out at the end of the first update. Anything that asks for a meter's position or size
  earlier — a script's main chunk, Initialize() or first Update() (`GetX`, `GetW`, `SetX`…), or `[Meter:X]` /
  `[Meter:W]` read by measures in the first update — first gets a provisional layout computed from the meters' options
  (X / Y with `r` / `R`, W / H, Padding, Hidden, Container, image and shape sizes, and String meters' text with the
  bound measures' values at that moment). The provisional layout never sets the window size.
- **Why:** judgment call — the manual does not say when meter geometry exists; the options are known at load, so a
  layout from them is the closest meaningful value (before, every value was 0 until the end of the first update).
- **Skin impact:** scripts that store a meter's position or size in Initialize() get values from the options; a String
  meter bound to a measure has its real width only after the first update.
- **Status:** emulated

#### Background image size (`BackgroundMode=0`)
- **Windows:** "All general image options are valid for Background"; mode 0 shows the image at its size.
- **Mac:** the window is at least as large as the image after ImageCrop / ImageRotate (and EXIF orientation with
  `UseExifOrientation=1`). Judgment call: a skin that sets `Background=` without `BackgroundMode` gets mode 0 (the
  manual's default, 1, would make the option do nothing).
- **Why:** the window must hold what is drawn.
- **Skin impact:** none.
- **Status:** identical (+ one judgment call)

#### Container
- **Windows:** content is clipped by the container; containers cannot be nested.
- **Mac:** the same. `[ContentMeter:X]` is in skin coordinates (judgment call). An invalid `Container=` is a log
  line, not a compatibility note.
- **Why:** as documented.
- **Skin impact:** none.
- **Status:** identical

### 6.2 Text and fonts

#### Font size
- **Windows:** `FontSize` is in points at 96 DPI.
- **Mac:** size in points = FontSize × 96 / 72 (FontSize=10 draws 13.33-point text), so text takes the same room as
  on Windows at 100 % scaling.
- **Why:** macOS uses 72 points per inch; Rainmeter's sizes assume 96 DPI.
- **Skin impact:** none.
- **Status:** emulated

#### Font substitution
- **Windows:** FontFace names an installed family; Arial when it is missing.
- **Mac:** installed or skin-registered family first; then a table of Microsoft fonts macOS does not ship:
  Segoe UI (and its weights) → system font with Segoe UI's line metrics, Calibri → system font, Consolas / Lucida
  Console → Menlo, Cambria / Constantia → Georgia, Tahoma → Verdana, Century Gothic → Futura, Bahnschrift → DIN
  Alternate, Microsoft YaHei → PingFang SC, Meiryo / Yu Gothic → Hiragino Sans, Malgun Gothic → Apple SD Gothic Neo,
  …; then full / PostScript names ("Fira Sans Bold") and names with style words ("Roboto Light Italic"); finally
  Arial. Marlett's window-control letters map to Unicode symbols. Segoe MDL2 Assets / Segoe Fluent Icons glyphs
  have no Mac equivalent.
- **Why:** those fonts belong to Microsoft and are not on a Mac. Only Segoe UI's line metrics are copied.
- **Skin impact:** text can be a little wider or narrower, and `ClipString` may cut at a different character.
  Icon fonts from Windows show empty boxes. Ship the font in `@Resources\Fonts` to get identical text.
- **Status:** emulated (Windows icon fonts: not supported)

#### System font designs (`System Rounded`, `SF Mono`, `New York`…)
- **Windows:** FontFace names an installed family; `System` is an old bitmap font, and Apple's font names fall back
  to Arial.
- **Mac:** after installed and skin fonts (an installed family of the same name still wins), `System` draws the Mac
  system font, `System Rounded` / `SF Pro Rounded` its rounded design, `System Mono` / `SF Mono` its monospaced
  design and `System Serif` / `New York` its serif design (also `ui-rounded`, `ui-monospace`, `ui-serif`). Weights,
  italic (keeping the weight; the rounded design and `Stretch` widths are slanted), style words ("System Rounded
  Semibold") and inline `Face` work as for any font. The editor's font menu lists them after System Font.
- **Why:** Deskset extension: macOS's own font designs have no installable family name.
- **Skin impact:** none for Windows skins except `FontFace=System`, drawn in the Mac system font instead of Arial.
- **Status:** Mac-only

#### Skin fonts (`@Resources\Fonts`, `LocalFont`)
- **Windows:** fonts in the root config's `@Resources\Fonts` "are automatically loaded"; `LocalFontN=` loads more.
  Fonts elsewhere in a package must be installed by the user.
- **Mac:** the same files (`.ttf`, `.otf`, `.ttc`, `.otc`) are registered for Deskset only — never installed in macOS —
  before the skin measures any text. The folder is read again on every load, refresh, installation and Refresh All
  (added, replaced and removed fonts are picked up; a missing folder is looked for again after 5 s), and skins already
  on screen are measured again.
  The installer additionally copies fonts that a package keeps elsewhere into `@Resources\Fonts` (see
  [§11.2](#112-skin-installer)).
- **Why:** macOS registers fonts per process.
- **Skin impact:** fonts added to `@Resources\Fonts` are picked up by "Refresh skin". A skin's fonts are available
  to every other skin in Deskset (as on Windows), but not to other Mac apps.
- **Status:** identical

#### AccurateText
- **Windows:** `AccurateText=0` (default) measures text GDI+-style with extra padding; 1 uses tighter metrics.
- **Mac:** 0 adds 1/6 em of horizontal padding on each side (the commonly cited GDI+ value); 1 uses CoreText's
  advance width. Trailing whitespace is not counted unless `TrailingSpaces=1`. Sizes are rounded up to whole pixels.
- **Why:** the exact GDI+ padding is not documented.
- **Skin impact:** String meters may be a pixel or two wider or narrower than on Windows.
- **Status:** emulated

#### Empty String meters
- **Windows:** since 3.0 a String meter with an empty string has no size.
- **Mac:** the same, except when the text is empty only because its measure has no data *on the Mac* (a Windows-only
  plugin, a registry value that is not emulated, a SysInfo type without a Mac answer): then the meter keeps the
  height of one line.
- **Why:** on Windows the value would be there; letting those rows collapse would pile the rows below onto each other
  (seen in FluentDash11's CPU / GPU panels).
- **Skin impact:** rows below a missing value keep their spacing; genuinely empty strings behave as in Rainmeter.
- **Status:** identical (+ Mac-only rule for unavailable data)

#### Anti-aliasing, Angle, clipping and tabs
- **Windows:** `AntiAlias=1` smooths text; `Angle` rotates without changing size or position; ClipString 1 / 2.
- **Mac:** `AntiAlias=0` draws aliased (jagged) text, as the option asks. Judgment calls: Angle rotates around the
  StringAlign anchor, clockwise for positive radians, and the SolidColor background is not rotated; ClipString=1
  wraps only when both W and H are set; ClipString=2 also puts "…" on the last visible line; a single long word is
  clipped without "…"; tab stops every 4 × font size; a trailing newline adds no empty line.
- **Why:** the manual is silent on these details.
- **Skin impact:** skins without `AntiAlias=1` look harsher than users expect on a Mac.
- **Status:** emulated

#### Inline options (`InlineSetting`, `InlinePattern`)
- **Windows:** drawn by DirectWrite.
- **Mac:** every documented InlineSetting is drawn with CoreText. Judgment calls: CharacterSpacing's leading space
  before a line's first character is kept as an indent; a later span of the same kind wins where two overlap;
  GradientColor with "alternative gamma" interpolates in linear light; each match gets its own gradient box; inline
  Shadow is clipped to the meter.
- **Why:** CoreText and DirectWrite shape and space text differently in details.
- **Skin impact:** small spacing differences; Typography features depend on the Mac font having them.
- **Status:** emulated

### 6.3 Skin files, variables, formulas and options

#### Skin files (`.ini` / `.inc`, `@Include`, `@Inherit`, `SyntaxVersion`)
- **Windows:** case-insensitive section and key names, `;` comment lines, quotes around a value ignored, a repeated
  section ignored, `@Include` merges a file as if pasted, `@Inherit=Sec1 | Sec2` (5.0) inherits keys from other sections
  in the skin, `[Rainmeter] SyntaxVersion` / `AppVersion` (5.0) select 5.0 syntax rules, relative paths from the skin
  folder.
- **Mac:** the same. Judgment calls: one pair of matching quotes (`"` or `'`) around a whole value is removed; a key
  repeated in one section of one file: the first wins; an `@Include` before any section is ignored with a warning;
  a missing include file is also looked for next to the including file and case-insensitively; `\` paths work;
  encodings UTF-8 / UTF-16 / UTF-32 (with or without BOM where detectable), otherwise the ANSI code page of the Mac's
  language (next entry); an unterminated `[Name` line is a section header; include limits 30 levels, 500 files, 32 MB
  per file; `@Inherit` merges parent sections left-to-right without overriding keys already defined in the section.
  `!WriteKeyValue` preserves line breaks as `#CRLF#` and quotes values with leading / trailing spaces; it only
  writes files under `#SKINSPATH#` or `#SETTINGSPATH#`, as documented.
- **Why:** the manual does not describe these edge cases; the fallbacks only apply when a file would otherwise be
  missing.
- **Skin impact:** none for valid skins.
- **Status:** identical (+ leniencies)

#### Legacy ANSI skin files (code page)
- **Windows:** the extended characters of an ANSI file follow "the Windows Codepage (locale) active in your Windows
  system": Windows-1252 in the US and Western Europe, GBK (936) on a Simplified Chinese Windows, Big5 (950) on a
  Traditional Chinese one. UTF-16 LE reads the same everywhere.
- **Mac:** the first language in System Settings > General > Language & Region stands for the Windows locale:
  Simplified Chinese → 936 (GBK), Traditional Chinese → 950 (Big5), Japanese → 932, Korean → 949, Thai → 874,
  Vietnamese → 1258, Cyrillic languages → 1251, Central European → 1250, Greek → 1253, Turkish → 1254, Hebrew → 1255,
  Arabic and Persian → 1256, Baltic → 1257, any other language → 1252. It is picked when the app starts and used for
  skin and include files, Lua scripts, QuotePlugin files, WebParser's CodePage=0 fallback, the Skin Studio and the
  installer. Files written back (`!WriteKeyValue`, the Skin Studio, variables kept on reinstall) stay in that code
  page; text it cannot hold switches the file to UTF-16 LE with BOM (the Studio's code view asks first). BOMs, UTF-16
  and valid UTF-8 are detected first; a file that is not valid in the code page is read as Windows-1252. The
  command-line modes do the same (`--render` follows `-AppleLanguages`, or `--languages`; with `--clock` it reads in
  1252 unless `--languages` says otherwise); `--self-test` keeps 1252. Deskset 0.1.0 read
  every ANSI file as Windows-1252.
- **Why:** macOS has no system code page; the Mac's language is the closest equivalent of the Windows locale
  (judgment call: only the first language counts).
- **Skin impact:** an ANSI skin in the code page of your language shows its text and font names correctly (a GBK skin
  with `FontFace=微软雅黑` draws in PingFang SC on a Mac set to Simplified Chinese). An ANSI skin in another code page
  shows wrong characters, as on a Windows set to another locale; save it as UTF-16 LE (or UTF-8) to fix it. A change
  of language applies the next time Deskset starts.
- **Status:** identical (judgment call)

#### Section variables in options without DynamicVariables
- **Windows:** "Section variables are always dynamic"; DynamicVariables=1 is needed to *update* them. The manual
  does not say what a non-dynamic option does with `[Name]`; skins that work (HDD Usage Bars, Mini Weather,
  HMNmeter2) show that it is resolved once and then kept.
- **Mac:** a section without DynamicVariables whose options name a measure or meter reads them once more when the
  first update reaches it (after the measures above it were updated and the meters above it were placed), and
  again after a `!SetOption` on it. This includes `MeterStyle` (`MeterStyle=StyleButton[MeasureState]`). A `[Name]`
  that names no section stays as written. Values that depend on section variables (a MeterStyle name, a Calc
  `Formula` or `IfCondition` naming a meter) are checked, and logged if wrong, only once they have resolved.
- **Why:** the evidence above; at load time there are no measure values or meter positions yet (judgment call on
  the exact moment).
- **Skin impact:** layouts that use `[Meter:X]` / `[Meter:W]` without DynamicVariables line up as on Windows; a
  measure value is its first value (Simple Clean's greeting shows the user name), and values meant to change still
  need `DynamicVariables=1`, as in Rainmeter.
- **Status:** emulated

#### Variables (details, environment variables, `[$Skin…]`, `[$Display…]`)
- **Windows:** `#Var#`, `[#Var]`, escapes `#*Var*#` / `[*Name*]`, character variables `[\x263A]` for x0–xFFFE, `[M:]` with
  up to ten decimals; Windows environment variables as `%Name%`. Rainmeter 5.0 adds `[%Name]` (nestable, escapable);
  skins with `SyntaxVersion=2` leave `%Name%` unchanged and use `[%Name]`. It also adds `[$Skin…]` (the skin's position
  and size, including physical pixel values and zoomed sizes, its DPI factor, zoom factor, z-position and visibility)
  and `[$Display…]` / `[$DisplayDevice…]` (positions, sizes, work areas, physical coordinates, virtual screen bounds,
  DPI factors, names, numbers and counts; without a number, the display that holds the skin).
- **Mac:** the same, plus: character variables accept any Unicode code point (emoji) and an upper-case `X`; a variable's
  value is scanned again where it is used (so `!SetVariable V "[MeasureCPU]"` behaves as text substitution); `#Var#` is
  resolved before section variables; `[M:%]` is clamped to 0–100; `[M:/N]` accepts any non-zero divisor; numbers are
  rounded half away from zero; `:EscapeRegExp` and `:EncodeURL` use exactly the manual's character sets.
  - Environment variables: `[%Name]` is always expanded; `%Name%` is expanded in options and bangs of skins with the
    default `SyntaxVersion=1` and left as written with `SyntaxVersion=2`. Only names Deskset knows are expanded, so text
    such as `%1`, `50%` or `%20` is untouched, and values of measures, meters and built-in variables are never expanded
    again. Names are case-insensitive and map as follows: `USERPROFILE` / `HOMEPATH` / `HOME` → the home folder, `APPDATA` / `LOCALAPPDATA` → `~/Library/Application Support`,
  `PROGRAMDATA` / `ALLUSERSPROFILE` → `/Library/Application Support`, `PROGRAMFILES` / `PROGRAMFILES(X86)` /
  `PROGRAMW6432` → `/Applications`, `TEMP` / `TMP` → the temporary folder, `PUBLIC` → `/Users/Shared`, `WINDIR` /
  `SYSTEMROOT` → `/System`, `HOMEDRIVE` / `SYSTEMDRIVE` → empty (so `%HOMEDRIVE%%HOMEPATH%` is the home folder),
  `USERNAME` → the user name, `COMPUTERNAME` / `USERDOMAIN` → the Mac's name (without `.local`),
  `NUMBER_OF_PROCESSORS` → the active core count, `OS` → `Windows_NT`, `PROCESSOR_ARCHITECTURE` → `ARM64` (Apple
  silicon) or `AMD64` (Intel); any other name reads Deskset's process environment (exact case first, then any
  case) and stays as written when it is not set. Answering `OS` and `PROCESSOR_ARCHITECTURE` the
    Windows way is a judgment call: skins compare them with Windows values.
  - `[$Skin…]` / `[$Display…]`: skin coordinates are points, so `[$SkinX/Y/W/H]` match Windows at 100 % scaling;
    physical values (`[$SkinPhysicalX/Y/W/H]`, `[$DisplayPhysical…]`) multiply by the display's backing scale (2 on
    Retina), independent of skin zoom; `[$SkinDpiFactor]` / `[$DisplayDpiFactor]` are `2` on Retina displays.
- **Why:** judgment calls where the manual is silent; macOS draws every Unicode plane; the Mac has none of Windows'
  environment variables.
- **Skin impact:** none for valid skins; paths built from other Windows-only environment variables usually do not exist.
- **Status:** identical (+ leniencies; environment variables: emulated)

#### Light and dark mode variables (`#MACAPPEARANCE#`, `#MACDARKMODE#`, `#MACACCENTCOLOR#`…)
- **Windows:** no such variables.
- **Mac:** dynamic built-in variables for the Mac's appearance: `#MACAPPEARANCE#` (`Dark` / `Light`, usable in
  `@Include=#@#Theme-#MACAPPEARANCE#.inc`), `#MACDARKMODE#` (1 / 0) and, as `R,G,B,A` for the current appearance,
  `#MACACCENTCOLOR#`, `#MACLABELCOLOR#`, `#MACSECONDARYLABELCOLOR#`, `#MACTERTIARYLABELCOLOR#` and
  `#MACSEPARATORCOLOR#`. They cannot be overridden in `[Variables]` or by `!SetVariable`, in `@Include` paths
  either. When the Mac switches between light and dark, the accent color changes or a clock, week or temperature
  setting does (next entry), each skin that uses one of them or of those variables runs
  `[Rainmeter] MacOnAppearanceChangeAction` (default `[!Refresh]`; written empty, nothing runs); other skins are left
  alone unless they write an action of their own. The action's variables are resolved when it runs (the new colors),
  and `[Variables]` built from the appearance variables are updated first, so `[!UpdateMeter *][!Redraw]` recolors
  DynamicVariables meters without a reload; an `@Include` chosen by `#MACAPPEARANCE#` changes only with a refresh.
- **Why:** Deskset extension: Mac widgets are expected to follow the appearance and the accent color.
- **Skin impact:** none for Windows skins; on Windows these names are undefined.
- **Status:** Mac-only

#### Clock, week and temperature variables (`#MACCLOCKHOURS#`, `#MACFIRSTWEEKDAY#`, `#MACTEMPERATUREUNIT#`)
- **Windows:** no such variables.
- **Mac:** `#MACCLOCKHOURS#` is `12` or `24` (Date & Time → 24-hour time, else the region's clock);
  `#MACFIRSTWEEKDAY#` is the first day of the week, `0` (Sunday) … `6` (Saturday), as `%w` counts (Language &
  Region); `#MACTEMPERATUREUNIT#` is `C` or `F` (Language & Region → Temperature, else the region's unit for weather).
  They behave like the appearance variables and share their trigger: they cannot be overridden, they are dynamic, and
  a change of one of these settings counts as an appearance change, so each skin that uses any `#MAC…#` variable runs
  `MacOnAppearanceChangeAction` (default `[!Refresh]`). The weather plugins' default times and `Units=Auto` follow the
  same settings. `--render` uses 24-hour, Sunday and °C unless `--clock-hours`, `--first-weekday` or
  `--temperature-unit` say otherwise ([§7.5](#75-deskset---render-for-skin-authors-and-testing)).
- **Why:** Deskset extension: "Automatic" settings in skins need the Mac's own choices.
- **Skin impact:** none for Windows skins; give an `Auto` value of your own (`ClockHoursAuto=#MACCLOCKHOURS#`).
- **Status:** Mac-only

#### Formulas
- **Windows:** the operators and functions of the Formulas page; precedence is not documented; `.5` must be written
  `0.5`; `&&` / `||` operands "must" be in parentheses; `?:` nests at most 30 deep; since Rainmeter 5.0, measure names and
  `$Skin…` / `$Display…` variables can be used without brackets in formulas throughout a skin.
- **Mac:** C-like precedence (lowest to highest: `?:`, `||`, `&&`, `= <>`, `< > <= >=`, `|`, `^`, `&`, `+ -`,
  `* / %`, unary `- + ~`, `**`). Division or modulo by zero and non-finite results give 0; `%` is C `fmod`;
  `Round(x)` rounds half away from zero; `Min` / `Max` take more than two arguments; unbracketed measure names
  and `$Skin…` / `$Display…` variables in formulas follow the 5.0 manual (whatever the `SyntaxVersion`). Leniencies: `.5`, `5.`, `1e3`,
  lower-case `0b` / `0o` / `0x` prefixes in every formula, `&&` / `||` without parentheses, `==`, no nesting limit;
  a plain number option reads its leading number (`12px` → 12).
- **Why:** a formula must never crash or return NaN; judgment calls where the manual is silent.
- **Skin impact:** none for valid formulas; some formulas Rainmeter rejects work on the Mac.
- **Status:** identical (+ leniencies)

#### Hex colors with a `0x` prefix
- **Windows:** the manual documents `RRGGBB[AA]` and `R,G,B[,A]` only.
- **Mac:** `0xRRGGBB` / `0xRRGGBBAA` (`0x` or `0X`) are accepted too.
- **Why:** judgment call — skins in the wild write every color this way (EasyInfo), so their authors evidently saw
  working colors.
- **Skin impact:** such skins show their intended colors.
- **Status:** emulated

#### Misspelled and legacy option names
- **Windows:** not documented, but skins that work use `ValueReminder` for `ValueRemainder` on Roundline / Rotator
  (Enigma's clocks, Elegant Watch) and their hands move.
- **Mac:** `ValueReminder` is accepted wherever `ValueRemainder` is (the correct spelling wins when both are set);
  the Image meter's deprecated `Path` works. Other misspellings (`GrayScale`, `Substitue`) are not aliased because
  nothing shows Rainmeter accepts them.
- **Why:** observed behaviour of working skins.
- **Skin impact:** analog clocks written with the misspelling move their hands.
- **Status:** identical (by observation)

#### Number formatting (NumOfDecimals, AutoScale, Scale, Percentual)
- **Windows:** AutoScale `0`, `1`, `1k`, `2`, `2k` with units k, M, G; a consistent space before the unit.
- **Mac:** units k, M, G, T; `1m` / `1g` / `1t` / `2m` / `2g` / `2t` accepted as an extension; the space is always
  added, even without a unit (`Text="%1 %"` with AutoScale shows "96.2  %"); the unit is chosen from the unrounded
  value; Scale with a decimal point shows 1 decimal unless NumOfDecimals is set; Percentual clamped to 0–100;
  printf rounding (2.5 → "2"); NumOfDecimals limited to 0–30.
- **Why:** judgment calls where the manual is silent (not verified against Windows).
- **Skin impact:** an AutoScale value may differ by a space or a last-digit rounding.
- **Status:** emulated

#### Time and Uptime formats
- **Windows:** strftime codes with the `#` flag; value = seconds since 1601; Rainmeter 5.0's `TimeStampFormat` also reads ordinal, week-number and ISO week dates and `%F`, `%g`, `%G`, `%u`, `%V`, `%z`, `%Z` (offsets converted to UTC); Uptime
  `%1`…`%4` with printf specs; FormatLocale uses Windows locale data.
- **Mac:** the same codes, including the new 5.0 `TimeStampFormat` codes.
  Unmasked `TimeStamp` values support parenthesized formulas and follow normal option-read timing
  (`DynamicVariables` and `!SetOption`). Missing or empty `TimeStamp` still uses the current clock, even with a
  nonempty mask, to preserve existing skins. This differs from the manual's missing-input error rule; the exact
  original empty-input behavior is unverified. See [TimeStamp input handling](compat/engine.md#timestamp-formulas-and-empty-input-compatibility).
  Judgment calls: `%r` is upper-case "10:55:03 PM"; `%Z` is the English zone name; unknown
  codes are shown as written; an empty Format means `%H:%M:%S`; with Format set, the number is the leading number
  of the text; TimeZone accepts fractional hours and is not applied to TimeStamp values (numeric ones included);
  TimeStamp parsing is lenient; AddDaysToHours defaults to 1; Uptime's number keeps fractions of a second. Locale
  formats (`%c`, `%x`) come from macOS (ICU) data.
  FormatLocale / TimeStampLocale understand Windows' three-letter language codes (`DEU`, `CHS`…) and `Language_Country`
  names from a built-in table of common locales.
- **Why:** macOS locale data; the manual is silent on the details.
- **Skin impact:** localized dates may be spelled slightly differently (e.g. a two-digit year in German `%c`); a rare
  Windows locale name that is not in the table uses the default locale.
- **Status:** emulated

#### Actions, bangs, Substitute and regular expressions
- **Windows:** `[!Bang arg "arg"]`, magic quotes `"""…"""`, legacy `!Rainmeter…` names; Rainmeter 5.0 adds `Group=a|b`
  (OR) and `Group=a&b` (AND) group selectors, 2-argument `[!SetOption Option Value]` (targeting the enclosing section),
  `!CommandMeasureGroup`, `!SetUpdate`, `!ForceEnableVisibleMode`, `!SetZoomFactor`, and
  colon-namespaced bangs (`!Skin:…`, `!TextEdit:…`, `!Loop:Reset`, `!ActionTimer:Execute/Stop`,
  `!RunCommand:Run/Close/Kill`, `!WebParser:Refetch/ClearResults`,
  `!RecycleManager:EmptyBin/EmptyBinSilent/OpenBin`, `!Audio:…`, `!NowPlaying:…`, `!Mouse:StartCapture/StopCapture`,
  `!WindowMessage:Send`); Substitute and RegExpSubstitute use PCRE.
- **Mac:** the same syntax, with the 5.0 bangs and group selectors above. Explicit `!Skin:` targets come first;
  classic commands retain their original argument order. The config aliases use the existing load, unload, toggle
  and edit operations. Group selectors match running skins once in load order, and magic-quoted values remain
  literal across direct, queued and group forwarding. Matching measure sections can omit selectors for unambiguous
  fixed payloads; combined omissions and measure-namespace Config placement remain unverified
  ([command routing](compat/engine.md#command-routing-rainmeter-50)). Bang names are case-insensitive; brackets inside quotes
  do not end a bang; text between bracketed bangs is ignored; `!Execute` nesting stops after 8 levels. Plain
  substitution is case-sensitive; `'a':'b'` is accepted (the manual says it fails). Regular expressions are PCRE
  patterns translated to ICU: `(?U)`,
  lookarounds and named groups work; `(?|…)` renumbers groups, `\K` is dropped, conditionals become plain
  alternatives, recursion is not supported; `\w`, `\d` and `(?i)` are Unicode-aware; `.` and `$` also treat `\r` as
  a line end; each regex operation stops after 1 second of CPU time (at most 10 seconds on a busy Mac).
- **Why:** macOS has ICU, not PCRE.
- **Skin impact:** common patterns such as `(?siU)<tag>(.*)</tag>` behave the same; exotic PCRE features may not
  match.
- **Status:** identical (common patterns) / partial (exotic PCRE)

#### Running Windows programs
- **Windows:** `["Program.exe"]` and `!Execute ["…"]` run a program, script or shortcut, often one that ships with the
  skin.
- **Mac:** URLs, files, folders and Mac apps open; a Windows program, script or shortcut (`.exe`, `.bat`, `.cmd`,
  `.lnk`, `.vbs`, `.ps1`…) is not opened, even when the file exists, and the skin's log says so.
- **Why:** macOS cannot run them; Finder would only show its "macOS doesn't support Microsoft Windows applications"
  alert.
- **Skin impact:** tools that come with a skin do nothing; the rest of the action runs.
- **Status:** not supported

#### Update interval, `Invisible` update rate and Counter
- **Windows:** `Update` minimum 16 ms, -1 = once; Rainmeter 5.0 accepts `Update=<visible> | Invisible <invisible>`
  (separate update rate while hidden; `Invisible 0` pauses regular updates while hidden, a refresh or `!Update` still updates), `!SetUpdate`, and `!ForceEnableVisibleMode`;
  Calc's `Counter` only resets when the skin is unloaded.
- **Mac:** the same.
- **Why:** as documented.
- **Skin impact:** none.
- **Status:** identical

#### Compatibility notes shown to users
- **Windows:** errors and warnings go to the log.
- **Mac:** the *Compatibility Notes* (menu and Manage window) list only things that work differently on the Mac:
  Windows-only measures and plugins, unsupported bangs, registry values and SysInfo types without a Mac answer,
  WebParser certificate flags, and — in the app — refused permissions, players
  without a Mac version and the WebNowPlaying browser extension (see [§4](#4-macos-permissions)). A permission note
  goes away by itself once the permission is granted. Mistakes in the skin itself (a missing MeterStyle, an invalid
  Container, a misspelled bang or measure type) are log lines only.
- **Why:** a skin's own mistakes behave the same in Rainmeter and are not a Mac difference.
- **Skin impact:** fewer, more relevant notes; authoring warnings are still in the log.
- **Status:** Mac-only

### 6.4 Measures

#### Measure actions that update their own measure
- **Windows:** [measure actions](https://docs-v5.rainmeter.net/manual/measures/general-options/) can run
  [!UpdateMeasure](https://docs-v5.rainmeter.net/manual/bangs/#UpdateMeasure) immediately. Normal condition actions
  fire on transitions; OnChangeAction ignores the initial value. Overlapping action-pass ordering is not documented.
- **Mac:** state is latched before callbacks, so finite self-updates do not crash or repeat an unchanged value's
  change action. After nested option reads, numbered actions use surviving option identities and their latest state;
  later checks use the current values. OnUpdateAction still runs for every update; loop limits remain in place.
- **Why:** judgment call for nested ordering: a resumed action pass must not overwrite newer results with stale data.
- **Skin impact:** existing skins need no changes. See [the detailed note](compat/engine.md#measure-actions-that-update-their-own-measure).
- **Status:** emulated (nested ordering judgment; ordinary behavior unchanged)

#### Measures that "were previously a plugin"
- **Windows:** SysInfo, Process, WebParser, RecycleManager, MediaKey, NowPlaying and WiFiStatus still work as
  `Measure=Plugin` + `Plugin=Name` (`Name.dll`, `Plugins\Name.dll`).
- **Mac:** both forms work; plugins implemented by Deskset are found either way.
- **Why:** as documented.
- **Skin impact:** old skins in plugin syntax work without a note.
- **Status:** identical

#### CPU
- **Windows:** 0–100; `Processor=0` all cores, N core N.
- **Mac:** Mach host statistics (user + system + nice). Cores are the Mac's logical cores (performance and
  efficiency cores on Apple silicon, no hyper-threading). The very first reading is the average since boot, then
  per-interval usage.
- **Why:** macOS source of CPU load; a first reading of 0 made fixed-size skins too narrow.
- **Skin impact:** per-core graphs show the Mac's core count.
- **Status:** emulated

#### Memory, PhysicalMemory, SwapMemory
- **Windows:** PhysicalMemory = RAM, SwapMemory = page file, Memory = RAM + page file ("commit charge").
- **Mac:** macOS swap stands in for the page file: PhysicalMemory = RAM (used = app + wired + compressed memory,
  Activity Monitor's "Memory Used"); SwapMemory = RAM + swap; Memory = both added (total = 2 × RAM + swap).
  `Free=1` gives total − used. MaxValue is automatic.
- **Why:** macOS has no fixed-size page file; the manual's definitions are followed literally.
- **Skin impact:** Mac users may expect SwapMemory to be swap only; Memory / SwapMemory percentages have no Activity
  Monitor counterpart.
- **Status:** emulated

#### NetIn / NetOut / NetTotal
- **Windows:** bytes per second; `Interface` = Best (default), 0 = all, N or an adapter name.
- **Mac:** Best = the active interface (wired before Wi-Fi); 0 = all active interfaces except VPN tunnels, AWDL,
  bridges and similar virtual ones (no double counting); a Windows adapter name (`Wi-Fi`, `Realtek PCIe GBE…`) or an
  index that does not exist falls back to Best (logged once). `Cumulative=1` reads shared per-interface totals kept
  across sessions. Debug → Network's Reset statistics and `!ResetStats` clear those totals without changing raw
  speed counters. Collection/save starts with cumulative use, repeats every two minutes for that session, and saves
  on exit. Details and remaining Windows comparison items: [Cumulative network statistics](compat/app.md#cumulative-network-statistics).
- **Why:** macOS interface names (`en0`) differ from Windows adapter names.
- **Skin impact:** skins that name a Windows adapter measure the active Mac interface.
- **Status:** emulated

#### FreeDiskSpace
- **Windows:** `Drive=C:`; Total, Label, Type, IgnoreRemovable.
- **Mac:** every drive letter (`C:`, `D:`, `C:\`) is the startup volume `/`; a bare name (`Data`) means
  `/Volumes/Data`; absolute paths work. On APFS the numbers are the container's (as Finder shows). Type from the
  volume's properties (USB disks count as Fixed).
- **Why:** macOS has no drive letters.
- **Skin impact:** D:, E:, F: repeat the startup disk; write `Drive=/Volumes/Backup` for another volume.
- **Status:** emulated

#### FreeDiskSpace `MacAvailable=1` (Finder's available space)
- **Windows:** FreeDiskSpace reports the free space; there is no other figure.
- **Mac:** `MacAvailable=1` reports Finder's "available" space: the free space plus purgeable space macOS frees by
  itself (caches, local snapshots, iCloud files) — tens of gigabytes more on many Macs. `InvertMeasure=1` then gives the
  used space as Finder counts it. Disk images, non-APFS and network volumes report their free space. A reading is kept
  for 30 s and made again in the background; until a volume's first reading arrives (it is waited for up to a quarter
  second) the measure reads −1 with an empty string.
- **Why:** the free space leaves purgeable space out, so a disk Finder shows 88 % full reads 99 % full.
- **Skin impact:** none for Windows skins (Rainmeter ignores the option); treat −1 as "loading".
- **Status:** Mac-only

#### SysInfo
- **Windows:** OS, user, network adapter, monitor and time-zone values.
- **Mac:** monitor values in points (monitor 1 = the primary screen), `SCREEN_SIZE` as "1920 x 1080", time-zone
  values with Windows sign conventions, OS values name macOS, `DOMAIN_WORKGROUP` is the SMB workgroup,
  `INTERNET_CONNECTIVITY` checks the default route (not the adapter in SysInfoData). Types without a Mac answer
  (`USER_SID`, `ADAPTER_GUID`) read 0 / empty with a compatibility note.
- **Why:** some types are Windows concepts.
- **Skin impact:** network adapter types need a Mac interface; monitor sizes are in points.
- **Status:** emulated / partial

#### Registry
- **Windows:** reads any registry value.
- **Mac:** there is no registry. Values skins commonly read for machine facts are answered with macOS equivalents
  (keys case-insensitive, `WOW6432Node` and `ControlSet00N` accepted): the Windows version keys under
  `HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion` (ProductName "macOS Tahoe", CurrentVersion, build numbers,
  RegisteredOwner…), WinSat `PrimaryAdapterString` (the chip name on Apple silicon, the graphics processor on an
  Intel Mac), `CentralProcessor\N` (ProcessorNameString,
  `~MHz` = 0 on Apple silicon), `NUMBER_OF_PROCESSORS`, `PROCESSOR_ARCHITECTURE`, `PROCESSOR_IDENTIFIER`, the computer
  name, `USERNAME`, `USERPROFILE` and the user shell folders (Desktop, Documents, Music, Pictures, Videos, Downloads).
  `HKCU\Control Panel\Desktop` `Wallpaper` is the path of the primary screen's current desktop picture ("" without a
  picture file), read again at every update. For a folder of rotating pictures macOS does not say which one is
  showing, so it is the folder's first picture by name (the one Chameleon samples too); the folder is looked into in
  the background, so the value stays empty until the measure's first update after that (a moment after the skin
  loads, or later for a measure that updates rarely, such as Enigma's `UpdateDivider=30`).
  Everything else reads 0 / empty and is listed once as a compatibility note. Video memory is not emulated on purpose:
  Apple silicon GPUs share the unified memory, so no number would mean the same thing.
- **Why:** a Mac answer is more useful than an empty row.
- **Skin impact:** version checks meant for Windows builds (`CurrentBuild >= 22000`) see a macOS build string
  such as "25F71", whose number value is 0. Skins that show video memory show 0. Wallpaper thumbnails (Enigma's
  layout options) show the desktop picture; with rotating pictures it may be another picture of the folder than the
  one on screen.
- **Status:** emulated (a fixed set of values)

#### Windows-only measures and plugins
- **Windows:** built-in Windows measures and third-party plugin DLLs.
- **Mac:** most are reimplemented (see the [matrix](#5-plugin-support-matrix)). Anything not provided — any other
  Windows DLL — reads 0 / empty, `!CommandMeasure` does nothing, and a compatibility note is shown. A String meter
  showing only such a value keeps one line of height.
- **Why:** Windows DLLs cannot run on macOS.
- **Skin impact:** those parts of a skin stay empty; the skin never crashes.
- **Status:** not supported (fallback)

#### Rainmeter 5.0 measure options (`DragDrop`, `NumberConversionFormat`)
- **Windows:** Rainmeter 5.0 builds in `Measure=DragDrop` (the former Drag&Drop plugin: `Action=None|Move|Copy|Shortcut|Delete`,
  `Path`, `Silent`, `OverrideExisting`, `ProcessAllFiles` with `$FileNr$` and `[$File]`, `Parent` and `Bounds` on child measures,
  `OnDropAction` / `OnEnterAction` / `OnLeaveAction` / `OnOverAction`; `FancyRenderer` was removed) and `NumberConversionFormat=Locale` on
  String, Registry and WebParser measures (numbers read in the Windows regional format, e.g. `1.234,56` as 1234.56).
- **Mac:** both supported (`Plugin=Drag&Drop` / `Plugin=DragDrop`, `Action=Path`, `ReplaceIfExists`, `OnDroppedAction` and legacy `$FileName$`/`$FileDirectory$`/`$FileType$`/`$FilePath$` tokens too); files are dropped from Finder. Folder drops report `$Type$=folder` and preserve full folder names in `$Name$`; `$MouseX$` / `$MouseY$` report screen coordinates. `Shortcut` makes a
  symbolic link instead of a `.lnk`, `Delete` moves the item to the Trash; `FancyRenderer` is ignored with a log line.
  Delete asks for confirmation unless `Silent=1`; cancelling leaves the files untouched. Confirmation stays above
  desktop skins without changing their saved window position. A multi-file drop asks once
  for the files selected by `ProcessAllFiles`. Copy, Move and Shortcut create missing destination folders and honor
  `OverrideExisting` (`ReplaceIfExists`); identical items and recursive folder destinations are left untouched. Replacements preserve the
  previous item if preparing or installing the new item fails. Hosts without a window decline deletion confirmation.
  `NumberConversionFormat=Locale` uses the number format of macOS Language & Region.
- **Why:** the Mac has no `.lnk` shortcuts and no Windows regional settings.
- **Skin impact:** shortcuts are symbolic links; Delete with `Silent=0` waits for the user's confirmation.
- **Status:** emulated

The [DragDrop manual](https://docs-v5.rainmeter.net/manual/measures/dragdrop/) specifies the delete-confirmation switch,
but does not specify dialog grouping or the order of confirmation and `OnDropAction`. Deskset publishes the dropped
path and runs `OnDropAction` when the drop is accepted; moving files to the Trash waits for confirmation. Windows
desktop comparison of those details remains pending. A directory collision with `ReplaceIfExists=1` replaces the
destination tree as a whole; Windows directory-merging behavior remains unconfirmed. `OnOverAction` runs on a 20 ms
hover timer while dragging within the bounds alongside native drag updates.

#### Other measure details (judgment calls)
- **Windows:** the manual does not settle these.
- **Mac:**
  - Calc, Net, WebParser, Script and the core plugin measures whose values change, without MinValue / MaxValue,
    widen their range from 0…1 by the values seen (Measures → Percentage); `MaxValue=100` alone gives 0…100.
  - Order inside one update: value → range → average → invert → IfConditions → IfAbove / IfBelow / IfEqual →
    IfMatch → OnChangeAction → OnUpdateAction. IfAbove / IfBelow re-arm once the value leaves the range; IfEqual
    compares rounded values; an `IfAboveAction` without its `IfAboveValue` never fires.
  - Loop always moves from StartValue towards EndValue by |Increment|.
  - Time values are local wall-clock seconds since 1601, in whole seconds.
  - PowerPlugin: `Percent` 100 and `ACLine` 1 on Macs without a battery; `Lifetime` -1 / "Unknown" while unknown;
    `Hz` / `MHz` = the rated clock on Intel Macs, the faster CPU cluster's current clock on Apple silicon (§9.3).
  - Process: `.exe` is dropped from ProcessName; Mac process names often differ from Windows executable names.
- **Why:** judgment calls where the manual is silent.
- **Skin impact:** edge cases only (a constant Calc bound to a Bar needs MaxValue, as in Rainmeter).
- **Status:** emulated

### 6.5 Meters and drawing

#### Bound measures (`MeasureName`, `MeasureName2`…)
- **Windows:** `%1`, `%2`… are the values of MeasureName, MeasureName2…
- **Mac:** the same; a `MeasureName` that names no measure leaves slot 1 empty (it does not shift MeasureName2
  into it); `%N` is replaced in one pass.
- **Why:** as documented.
- **Skin impact:** none.
- **Status:** identical

#### Image files
- **Windows:** ".png is assumed" without an extension; png, jpg, bmp, gif, tif, webp, ico.
- **Mac:** the same, plus jpeg, jpe, dib, tiff and heic; a name whose extension is not an image type (a measure
  value like "12.5") also gets `.png` unless that exact file exists; files are re-checked on every use, so edited
  images show up without DynamicVariables; images larger than 8192 px per side are downsampled.
- **Why:** leniencies that cannot break a valid skin; the size cap bounds memory.
- **Skin impact:** none for normal images.
- **Status:** identical (+ leniencies)

#### Image options
- **Windows:** General Image Options; order of operations and color maths not documented.
- **Mac:** ImageFlip before ImageRotate (clockwise); crop and rotate after EXIF orientation; crop areas outside the
  image are transparent; ImageTint multiplies; Greyscale uses Rec. 601 weights; ColorMatrix replaces ImageTint /
  ImageAlpha (Greyscale still first); PreserveAspectRatio with only one of W / H follows the aspect ratio unless
  `PreserveAspectRatio=0` is written; masks keep the more transparent alpha; `UseExifOrientation=1` is honoured
  (default 0 = pixels as stored). Histogram supports the documented primary, secondary and overlap image rotation
  and color-matrix options, including the distinct `BothImageColorMatrixN` spelling. Histogram images with neither
  rotation nor a matrix retain their existing crop and CoreGraphics tint/greyscale path; rotation or a matrix uses
  the shared image-processing path above.
- **Why:** judgment calls where the manual is silent; CoreGraphics scaling.
- **Skin impact:** tinted or greyscaled images may differ slightly in tone.
- **Status:** emulated / partial

#### SF Symbols as images (`ImageName=sf:cpu.fill`)
- **Windows:** `sf:cpu.fill` is just a missing file.
- **Mac:** `sf:<symbol name>` draws that SF Symbol in Image meters (also as `MaskImageName` or a measure's value),
  `ButtonImage`, `BarImage` and the skin's `Background`. It is white, so ImageTint colors it and ImageAlpha,
  Greyscale, ColorMatrix, flip, rotate, crop, Tile and ScaleMargins work; it is rendered at the pixels it covers and
  stays sharp. `MacSymbolSize` (default 16) sets its size without W / H, `MacSymbolWeight` its weight (Ultralight …
  Black), `MacSymbolRendering` Monochrome (default), Hierarchical (one color in several strengths), Multicolor (the
  symbol's own colors, plain parts white) or Palette (colors of the skin's choosing, next entry). With W and H it keeps its shape (PreserveAspectRatio defaults to 1, or to
  0 with ScaleMargins, which then nine-slices it). A Button shows it in every state, at half opacity while pressed.
  Unknown names give a compatibility note (taken back when a measure's value names a known one); `sf:` alone
  (`sf:%1` or `sf:[Measure]` before the measure has a value) is no image and no note. Bitmap, Rotator and Histogram
  cannot use symbols (note, nothing drawn).
- **Why:** Deskset extension: the Mac's icon set, without image files.
- **Skin impact:** none for Windows skins; on Windows such images are missing.
- **Status:** Mac-only

#### Palette symbols (`MacSymbolRendering=Palette`, `MacSymbolColors`)
- **Windows:** no SF Symbols.
- **Mac:** `MacSymbolRendering=Palette` with `MacSymbolColors=c1|c2|c3` draws a symbol's primary, secondary and
  tertiary layers in those colors (alpha included; variables, formulas and measure values work). Which part is in
  which layer is Apple's design (`cloud.sun.fill`: cloud, then sun). Layers past the last color take the last color;
  an entry that is not a color is white; no colors at all draws as Monochrome; other renderings ignore the option.
  ImageTint multiplies the colors (leave it white); ImageAlpha fades them. MacWeather's `Type=SymbolPalette` gives the
  colors for the current weather symbol.
- **Why:** Deskset extension: Multicolor paints weather clouds white in any look; a palette gives a yellow sun on a
  cloud in the text's color on light and dark backgrounds.
- **Skin impact:** none for Windows skins.
- **Status:** Mac-only

#### Decoding an image at the size it is drawn (`MacDecodeSize=Drawn`)
- **Windows:** image files are loaded whole.
- **Mac:** `MacDecodeSize=Drawn` on an Image meter decodes the file at the pixels it covers where it is drawn (W × H
  times the backing scale, never more than the file has); `File` (default) decodes it whole. Sizes, ImageCrop and hit
  tests stay in the file's pixels; tiled images and symbols are decoded as usual. The size and EXIF orientation of a
  file of 4 megapixels or more come from its header, without decoding it.
- **Why:** Deskset extension: a 48-megapixel photo takes about 186 MB decoded whole, a few MB at a frame's size.
- **Skin impact:** none for Windows skins, where the option is ignored.
- **Status:** Mac-only

#### Bar, Bitmap, Button
- **Windows:** documented on the Bar, Bitmap and Button pages.
- **Mac:** Bar fill lengths are whole pixels; BarImage is drawn at its own size and BarBorder ends are always drawn.
  Bitmap / Button strips are horizontal when the image is wider than tall; BitmapZeroFrame and transitions as
  documented; BitmapAlign like StringAlign. Button hit tests ignore transparent pixels; a Button's own mouse actions
  still run.
- **Why:** judgment calls where the manual is silent.
- **Skin impact:** none expected.
- **Status:** emulated

#### Roundline and Rotator
- **Windows:** several defaults and the modulo details are not documented.
- **Mac:** defaults StartAngle 0, RotationAngle 2π, LineStart 0, LineLength 0; ValueRemainder uses a floating-point
  modulo (hands move smoothly), negative values wrap, MinValue / MaxValue are ignored in that mode; no bound measure
  = 100 %; Solid with ControlStart / ControlLength draws a sector; Rotator images are drawn at their pixel size (not
  clipped to W×H) and always smoothed.
- **Why:** the manual's clock example only works this way; the rest are judgment calls.
- **Skin impact:** clock hands move smoothly when the value is fractional.
- **Status:** emulated

#### Line and Histogram
- **Windows:** documented on the Line and Histogram pages.
- **Mac:** GraphOrientation=Horizontal is the vertical graph turned 90° clockwise; history not yet filled reads as 0
  (a new graph starts as a flat line); without AutoScale the range runs from the lowest MinValue to the highest
  MaxValue (Line) or each measure's own range (Histogram); HorizontalLines draws 3 lines at the quarters;
  LineColor defaults to white; hidden meters keep sampling, and `!UpdateMeter` also adds a sample. Histogram image
  rotation uses the cropped image's rotated bounding box for the meter size and history length; W/H do not resize
  the image. The graph reveals the transformed image through its columns in the final meter coordinates. Color
  matrices override ImageTint and ImageAlpha. The first configured image still defines the size when loadable;
  missing images fall back to the part color. Different image sizes are outside the documented requirements.
- **Why:** judgment calls where the manual is silent.
- **Skin impact:** a new graph starts flat instead of growing from one edge. Combined crop/flip/rotation ordering
  and color rounding have local tests; a Windows desktop comparison remains pending.
- **Status:** emulated

#### Shape
- **Windows:** Direct2D geometry (`StrokeLineJoin` accepts `Miter`, `Bevel`, `Round`, `MiterOrBevel` in 5.0).
- **Mac:** CoreGraphics. W / H from the stroked bounds rounded to whole pixels (matches the manual's screenshots);
  miter joins past the limit are beveled; dashes restart per figure; shapes are always anti-aliased; an empty
  required parameter counts as 0 (FluentDash11 writes `Rectangle ,,100,50,8`); `StrokeType` and a Combine `Consume`
  flag are accepted extensions; combined shapes' bounds are an upper bound. Gradient geometry, Arc sweep direction
  and transform anchors follow documented defaults with CSS / SVG-like choices where the manual is silent.
- **Why:** CoreGraphics instead of Direct2D.
- **Skin impact:** very sharp mitered corners and combined shapes can differ by a pixel.
- **Status:** emulated

#### Rainmeter 5.0 meters (`Meter=SVG`, `Meter=TextEdit`, `StringAlign=Justify`)
- **Windows:** Rainmeter 5.0 adds `Meter=SVG` (`SVGImage` names a `.svg` file or holds inline SVG code; `Attribute`,
  `Attribute2`, … change element attributes by ID, on the root `svg` element or on every element with `*`),
  `Meter=TextEdit` (editable text fields: single-line and multiline, selection, copy and paste, undo, scrolling,
  placeholders, password masking, input filtering, read-only; `[$Input]` and `[$Input:MatchN]` in its actions;
  `!TextEdit:Focus`, `:Dismiss`, `:Submit`, `:Select`, `:SelectAll`, `:SetText`, `:Clear`, `:Reset`, `:ScrollByLine`,
  `:ResetScroll`) and `StringAlign=Justify` (with `JustifyTop`, `JustifyCenter`, `JustifyBottom`).
- **Mac:** `Meter=SVG` renders basic geometry, linear and radial gradients, local `defs` / `use` references,
  `clipPath` and base64 PNG/JPEG images with CoreGraphics. Gradient transforms, units and spread methods,
  nested clipping, group opacity and image aspect ratios are supported. `AttributeN` changes also update
  referenced resources. See [SVG resources](compat/engine.md#svg-resources) for limits and verification status.
  `Meter=TextEdit` draws and edits in the skin itself, with the macOS ⌘
  shortcuts (⌘A, ⌘C, ⌘X, ⌘V, ⌘Z). Caret navigation, Shift selection, pointer selection and overflow scrolling
  use the same shaped layout as drawing. ReadOnly fields retain selection, copy and scrolling; Password blocks
  copy and cut. Caret, selection and focus decorations work independently of the update interval.
  With `DynamicVariables=1`, `InitialText` follows variables until focus, then stays locked through dismiss/submit;
  `!TextEdit:Reset` reopens changes until the next focus. Unchanged defaults preserve explicit `SetText`/`Clear` edits.
  Static defaults remain static, and `!SetOption InitialText` is ignored as documented.
  See [TextEdit editing](compat/engine.md#textedit-editing) for the remaining interaction limits.
  Justified text aligns every wrapped line but the last.
- **Why:** CoreGraphics / CoreText drawing; ⌘ instead of Ctrl on the Mac.
- **Skin impact:** SVG filters, `<text>` and `<foreignObject>` are outside the documented Windows SVG subset
  and are not drawn. External image references are not loaded. Other embedded image codecs remain unverified.
- **Status:** emulated

#### Mouse hit areas
- **Windows:** fully transparent pixels of a skin are not clickable.
- **Mac:** meter rectangles catch the mouse (Shape: its solid parts; Button: its opaque pixels); clicks on fully
  transparent pixels pass to what is behind.
- **Why:** AppKit hit-tests borderless transparent windows by pixel alpha.
- **Skin impact:** a meter with an invisible `SolidColor=0,0,0,1` catches clicks, as on Windows. Glass (`MacGlass`,
  [§6.8](#68-deskset-extensions)) catches clicks too, for its meter's own mouse actions.
- **Status:** identical

### 6.6 Actions and mouse

#### `!Delay`
- **Windows:** "the skin will be unresponsive" during the delay.
- **Mac:** the rest of the action runs later; the skin keeps updating; a refresh or unload cancels the pending part.
- **Why:** blocking would freeze every skin and the app.
- **Skin impact:** an update can run in the middle of a delayed action.
- **Status:** emulated

#### OnFocusAction, OnUnfocusAction, OnWakeAction
- **Windows:** run "at the very end of the update cycle".
- **Mac:** focus actions run when the focus changes (an `Update=-1` skin would never reach another update);
  OnWakeAction runs at the end of the first update after the Mac wakes (right away for `Update=-1`).
- **Why:** see above.
- **Skin impact:** none expected.
- **Status:** emulated

#### Formulas in bangs
- **Windows:** measures in a (formula) used in a bang do not need DynamicVariables.
- **Mac:** a `!SetOption` value that is one parenthesized formula naming measures is evaluated when the bang runs;
  Calc `Formula` / `IfCondition` set by `!SetOption` are stored as written; `!SetVariable` / `!WriteKeyValue`
  results keep up to 10 decimals.
- **Why:** judgment on the details.
- **Skin impact:** none expected.
- **Status:** identical

#### Variables (`#Var#`) in action options
- **Windows:** the Option Types page says that with `#VarName#` in an action option "the current value" is used; the
  Variables page says section variables in bangs are automatically dynamic and does not say the same of `#Var#`.
- **Mac:** `#Var#` in an action option (mouse actions, IfTrueAction, OnUpdateAction, FinishAction…) is replaced when
  the section's options are read — at load, after a `!SetOption` on the section, and at every update with
  `DynamicVariables=1`. Section variables (`[Measure]`), the nesting form `[#Var]` and escapes are resolved when the
  action runs.
- **Why:** judgment call where the manual's pages disagree.
- **Skin impact:** after `!SetVariable`, an action of a section without DynamicVariables still uses the old `#Var#`
  value. Set `DynamicVariables=1` on that section, or write `[#Var]`, which always gives the current value.
- **Status:** emulated (judgment call)

#### Keyboard modifiers and scrolling
- **Windows:** Ctrl overrides Draggable / SnapEdges while dragging; mouse wheel actions.
- **Mac:** ⌘ replaces Ctrl (Control-click opens the context menu on a Mac); scroll actions follow the physical
  direction (natural scrolling undone); a trackpad fires one scroll action per 24 points of movement, none during
  momentum. Details in [§7.2](#72-mouse).
- **Why:** macOS conventions.
- **Skin impact:** none.
- **Status:** emulated

#### App, menu and system bangs (`!SetWallpaper`, `!SetClip`, `!Play…`, `!SkinMenu`, `!Manage`, `!EditSkin`…)
- **Windows:** an action's bangs run in the order they are written, each before the next.
- **Mac:** the desktop skins run on a thread of their own (the default). `!SkinMenu`, `!SkinCustomMenu`, `!TrayMenu`,
  `!SetClip` and `!SetWallpaper` suspend the remaining bangs of the current action without blocking the skin's thread:
  menu items are captured at that point on the target skin's executor, and the rest of the action resumes once the menu
  closes (after queueing any chosen item's action) or once the pasteboard or desktop picture has been updated on the
  main thread. `!Play`, `!PlayLoop`, `!PlayStop`, `!Manage`, `!About`, `!Debug` and `!EditSkin` (and host bangs in
  `OnCloseAction`) run on the main thread after the current piece of skin work. Config bangs (`!ActivateConfig`,
  `!Refresh`…) always ran after the action. With `SkinThreading=main` they run in place.
- **Why:** menus, windows, the pasteboard, the wallpaper and sounds belong to the main thread, which a skin's thread
  never blocks waiting for.
- **Skin impact:** sequences such as `[!SetVariable …][!SkinCustomMenu][!SetVariable …]` and
  `[!SetWallpaper …][!UpdateMeasure MeasureChameleon]` keep their written order without needing `!Delay` (Chameleon's
  palette sampling itself still completes asynchronously in the background).
  A measure's own actions (IfCondition…, IfMatch…, OnChangeAction, OnUpdateAction) wait for one another in every
  mode: its OnUpdateAction runs after a menu opened by its IfTrueAction has closed. The measures and meters after it in
  the same update go on meanwhile, so a menu never holds up the skin's other work; whether Rainmeter runs them before
  or after the menu closes has not been compared on a Windows desktop.
- **Status:** emulated

#### Bangs between skins in the experimental worker pool
- **Windows:** bangs in an action run in their written order.
- **Mac:** `SkinThreading=pool` uses two shared workers. Peer bangs are always queued, including between skins on the
  same worker. Each sender's bangs reach each target in order; the sender continues before their effects necessarily
  finish. Self-directed bangs run in place. The default `engine` mode and `main` keep in-place peer delivery.
- **Why:** message ordering must not depend on worker placement, and workers never wait for one another.
- **Skin impact:** put work that depends on a peer bang in the target's action. At quit, close actions are queued in
  reverse load order before their targets close, within the existing two-second total budget. If a worker stalls,
  the last 250 ms are reserved for the other worker; a late close action may miss a closed target (logged).
- **Status:** emulated

#### Mouse decisions while the engine thread is busy
- **Windows:** not described; a skin takes a click with its meters as they are when the click comes.
- **Mac:** the skin window decides at once, from the skin's last finished state, whether a press may drag, whether a
  right click opens the skin menu, whether a Button is under the pointer and which cursor to show; the click's
  actions run on the skin's thread. All desktop skins share that thread: while one keeps it busy, the others' hover
  actions wait, and a click then is decided on the skin as it was before the hover (a button a `MouseOverAction` was
  about to show is not there yet: a right click opens the skin menu, a press may drag). With `SkinThreading=main`
  the live skin decides. With the experimental `SkinThreading=pool`, only skins sharing a busy worker wait.
- **Why:** the window must answer macOS at once; waiting for a busy skin thread would freeze the app.
- **Skin impact:** only while another skin holds the thread longer than a pointer move and a click take.
- **Status:** emulated

#### Runaway actions
- **Windows:** no documented limit.
- **Mac:** actions that keep triggering each other stop after 20 000 steps per update or 16 nesting levels (logged);
  `!Update` inside an update is ignored.
- **Why:** a skin must never hang the app.
- **Skin impact:** only skins that would hang.
- **Status:** Mac-only

### 6.7 Safety limits

- **Windows:** the manual gives no limits.
- **Mac:** X, Y, W, H within ±1 000 000 points; skin windows at most 8192 points per side (16 384 in `--render`);
  String meter text cut at 32 768 UTF-16 units (4 096 inline ranges, 5 000 lines); FontSize 0…1000; images decoded
  at most 8192 px per side, ImageCrop sizes at most 32 768 px, images whose processed copy would exceed 16.7 million
  pixels drawn without their colour processing (tint, Greyscale, ColorMatrix); at most 500 distinct log-once
  messages and notes per skin and 256 pending `!Delay`s.
- **Why:** hostile or broken formulas must not exhaust memory or crash the app.
- **Skin impact:** none for real skins.
- **Status:** Mac-only

### 6.8 Deskset extensions

Options Rainmeter does not have. Their names start with `Mac`; Rainmeter ignores options it does not know, so a skin
that uses them still loads there, only without the effect. The Mac look extensions are listed with the areas they
belong to: system font designs ([§6.2](#62-text-and-fonts)), light and dark mode variables and the clock, week and
temperature variables with `MacOnAppearanceChangeAction` ([§6.3](#63-skin-files-variables-formulas-and-options)), and SF Symbols as images with
the `MacSymbol…` options ([§6.5](#65-meters-and-drawing)); FreeDiskSpace's `MacAvailable` (Finder's available space) is
with the measures ([§6.4](#64-measures)), NowPlaying's `PlayerType=MacPermission` with the music players
([§10.4](#104-music-players-nowplaying-itunes-webnowplaying-mediakey)), AudioLevel's `Type=MacPermission` with the audio plugins
([§10.1](#101-audiolevel-visualizers-and-level-meters)), Chameleon's `CropDesktop=Skin` with the desktop plugins
([§10.7](#107-window-desktop-and-color-plugins-third-party)). Deskset's own plugins are with the plugins of their area:
MacSensors with the hardware sensors ([§9.3](#93-hardware-sensors-coretemp-speedfan-msi-afterburner-macsensors)),
MacWeather and MacSun in [§10.8](#108-weather-and-sun-deskset-extensions).

#### MacGlass: glass behind a skin or behind a meter
- **Windows:** no counterpart (Rainmeter ignores the options).
- **Mac:** `MacGlass=None|Regular|Clear` (default None) in `[Rainmeter]` puts glass behind the whole skin; on any meter
  it puts glass behind the meter's frame (Padding included). `MacGlassCornerRadius=` rounds it (points, default 0, at
  most half the shorter side) and `MacGlassTint=` tints it (any color). The glass is behind everything the skin draws:
  the skin's own glass first, then the meters' in drawing order (file order, with a container's content at the
  container's place). At most 64 pieces of glass per skin.
- **Why:** the Mac's glass look (Liquid Glass on macOS 26) has no Rainmeter option.
- **Skin impact:** none for skins that do not use it.
- **Status:** Mac-only

#### MacGlass on Shape meters, containers, hidden and transformed meters
- **Windows:** no counterpart.
- **Mac:** a Shape meter whose first shape (`Shape`) is a `Rectangle` gets glass in that rectangle, with its corners
  (the smaller radius when RadiusX and RadiusY differ); an `Offset` moves it along, while `Rotate`, `Scale`, `Skew`,
  another first shape, or a `Shape` that is missing, unreadable, a Combine or consumed by one, use the meter's frame.
  `MacGlassCornerRadius` wins over the shape's corners. Hidden meters, meters of zero size, meters in a hidden
  container and meters turned, scaled or skewed by a `TransformationMatrix` have no glass. Content of a container has
  its glass cut off at the container's frame (a rectangle, not the container's pixels); a container's own glass is
  shown.
- **Why:** a piece of glass is a rounded rectangle; it cannot follow a path or a pixel mask.
- **Skin impact:** put glass behind a Rectangle shape, or give a meter its own `MacGlassCornerRadius`.
- **Status:** Mac-only

#### MacGlass follows variables, `!SetOption` and redraws
- **Windows:** `[Rainmeter]` options are fixed apart from the context menu.
- **Mac:** on meters the options are read like any option (DynamicVariables, `!SetOption`), so glass can be turned on,
  off or changed while the skin runs. The `[Rainmeter]` options are read again at every redraw with variables resolved,
  like `ContextTitle`, and `!SetOption Rainmeter MacGlass…` works. A change shows at the next redraw (an update,
  `!Redraw`…), like `!HideMeter`.
- **Why:** glass that reacts to the skin without a refresh.
- **Skin impact:** none.
- **Status:** Mac-only

#### How the glass is shown, clicks and FrostedGlass
- **Windows:** no counterpart.
- **Mac:** the glass is part of the skin window, under the skin's drawing. macOS 26 and later: Liquid Glass
  (`NSGlassEffectView`) with the style, corners and tint. macOS 13–15: a blur of what is behind the window
  (`NSVisualEffectView`; Regular = popover material, Clear = HUD material), rounded, the tint laid over it. The glass
  follows the window's alpha, fades, level and moves exactly. It counts as a solid part of the skin: clicks, drags and
  hover work on it even where the skin draws nothing, and a meter's mouse actions, hover actions, tooltip and cursor
  work on all of its glass, also where the glass lies outside the meter's frame (a Button's `ButtonCommand` still
  needs the image's opaque pixels). FrostedGlass's rounded corners cut it off too.
  `DESKSET_LEGACY_GLASS=1` shows the macOS 13–15 glass on macOS 26 for comparison.
- **Why:** Liquid Glass exists only on macOS 26.
- **Skin impact:** the glass looks different before macOS 26 (a frosted blur without Liquid Glass's lensing and shine).
- **Status:** Mac-only

#### MacGlass where there is no window
- **Windows:** no counterpart.
- **Mac:** `--render`, the Skin Studio's canvas and thumbnails draw a stand-in: a translucent white fill (the tint over
  it) with a hairline edge, in the glass's shape and behind everything drawn (a Studio picture of several layers too),
  drawn for `--render`'s `--background` or the Studio's backdrop.
- **Why:** nothing is behind an image to see through.
- **Skin impact:** `--render` images do not show real glass.
- **Status:** Mac-only

---

## 7. App, windows and bangs

Everything the menu bar app does around the engine: one borderless window per skin, window settings (Rainmeter keeps
them in Rainmeter.ini, Deskset in `~/Library/Application Support/Deskset/state.json`), mouse handling, menus, and the
window, config and app bangs. Details: [`compat/app.md`](compat/app.md).

### 7.1 Skin windows

#### Window levels (`AlwaysOnTop`, `!ZPos`)
- **Windows:** 2 Stay Topmost, 1 Topmost, 0 Normal (default), -1 Bottom, -2 On Desktop; skins other than Bottom stay
  visible when showing the desktop.
- **Mac:** macOS window levels. On Desktop = just above the Finder's desktop icons (still clickable and draggable);
  Bottom = below normal windows; Normal = the normal level; Topmost = the floating level; Stay Topmost = just below the
  menu bar (it covers the Dock). Every skin is on all Spaces. All positions except Bottom stay put during Show Desktop,
  Mission Control and Stage Manager; Bottom is hidden by them. Topmost and Stay Topmost also show over full-screen apps.
  Skins sharing a position are stacked by Load Order, then name.
- **Why:** macOS has window levels instead of Windows' Z-order bands.
- **Skin impact:** none intended; Stay Topmost skins cover the Dock.
- **Status:** emulated

#### New skins start On Desktop
- **Windows:** a config loaded for the first time starts at AlwaysOnTop=0 (Normal).
- **Mac:** it starts On Desktop (-2) unless the skin sets `DefaultAlwaysOnTop`.
- **Why:** product decision — Mac users expect widgets on the desktop, not over their documents.
- **Skin impact:** a newly loaded skin sits behind all windows; change it in the skin menu → Position.
- **Status:** emulated (judgment call)

#### `Default…` options in `[Rainmeter]` and skin zoom
- **Windows:** `DefaultWindowX/Y`, `DefaultAnchorX/Y`, `DefaultSavePosition`, `DefaultAlwaysOnTop`, `DefaultDraggable`,
  `DefaultSnapEdges`, `DefaultStartHidden`, `DefaultAlphaValue`, `DefaultOnHover`, `DefaultFadeDuration`,
  `DefaultClickThrough`, `DefaultKeepOnScreen`, `DefaultAutoSelectScreen` seed a config's settings the first time.
  Rainmeter 5.0 zooms a skin from 10 % to 500 % (the skin's `Zoom` setting in Rainmeter.ini), from the skin menu
  (Settings → Zoom), by dragging the edges of selected skins, or with `!SetZoomFactor Factor|Default [Config|*]`; the
  global default is `DefaultZoom` / `ForceDefaultZoom` in Rainmeter.ini's `[Rainmeter]` section (Manage → Settings).
- **Mac:** the `Default…` options work the same, with state.json in place of Rainmeter.ini; positions accept the WindowX /
  WindowY forms (`%`, `R` / `B`, formulas, `@N`), and anchors continue to apply during resizing. Zoom uses integer
  percentages from 10–500%. Manage has a Zoom field/stepper; Settings → Skins has Default zoom and Force. The skin
  menu's Zoom contains Default and 80–150% presets at 10-point intervals, inserting a current custom value
  as a checked no-op. Missing `Zoom` inherits the global default; explicit 100% is an override. Default clears it;
  Force disables per-skin controls but preserves overrides for when Force is turned off. The official 5.0
  `!SetZoomFactor Factor|Default [Config|*]` and `!SetZoomFactorGroup Factor|Default Group` use the same behavior.
  Rendering, window size and mouse/hover/tooltip coordinates follow effective zoom; changes redraw independently
  of regular update intervals. Layouts retain the native `Zoom`, `DefaultZoom`, `ForceDefaultZoom` and `SelectedColor`.
- **Why:** macOS positions are points; skin zoom and display backing scale remain separate. Global controls use the
  existing Mac Settings window. Windows desktop comparison remains pending.
- **Skin impact:** users can change zoom through menus, Manage, selection edges or bangs. See [App](compat/app.md)
  for inheritance, selection and group-menu details.
- **Status:** emulated / partial (platform geometry and pending Windows desktop comparison)

#### Dragging, `DragMargins` and the Ctrl override
- **Windows:** Draggable (default 1); a LeftMouseDownAction disables dragging; DragMargins limits where a drag can
  start; holding Ctrl overrides mouse actions and Draggable.
- **Mac:** the same rules; a drag starts after 3 points of movement. The override key is **⌘ (Command)**: ⌘-drag moves
  any skin and runs no click action; ⌘ while dragging inverts SnapEdges. The position is saved when the drag ends. A
  `!Move` or `!SetWindowPosition` the skin runs during a press that may drag it waits for the release: a drag wins and
  the move is dropped; a press that did not drag gets the move then.
- **Why:** on the Mac, Control-click is the secondary (right) click. The manual does not say what a `!Move` during a
  drag does (judgment call).
- **Skin impact:** read-me files that say "hold CTRL" mean ⌘ on the Mac. A skin that moves itself while it is dragged
  ends where the pointer let go of it.
- **Status:** emulated

#### Global `DisableDragging`
- **Windows:** `DisableDragging` defaults to `0`; enabling it prevents mouse dragging of active skins
  (<https://docs.rainmeter.net/manual/settings/rainmeter-section/#DisableDragging>).
- **Mac:** Settings → Skins provides Disable dragging. The saved option blocks ordinary mouse drags for existing
  and newly loaded skins without changing their Draggable preferences, and ends an ordinary or selected-skin drag
  already in progress.
  Disabling it requires a new press before dragging again. Click actions and programmatic moves remain available;
  the existing Command override and selected-skin keyboard/resize rules are retained.
- **Why:** the global mouse setting is separate from each skin's saved preferences.
- **Skin impact:** ordinary accidental dragging can be disabled without rewriting individual skin settings.
- **Status:** partial. Windows precedence against Ctrl override, selected-skin keyboard movement and resizing remains
  unverified; see [details](compat/app.md#global-disabledragging).

#### `DragGroup` (moving several skins together)
- **Windows:** skins of a DragGroup can be selected and dragged together.
- **Mac:** Control-Option-click or the menu's Select skin selects a skin, including its DragGroup. Selected skins
  move together and share menu settings; normal skin mouse actions, hover and tooltips are suspended. Edge dragging
  adds the same percentage-point change to each selected skin, clamped to 10–500%; corner drags lock to one axis.
  Left/top drags shift the group by the primary skin's size change, following 5.0 RC1, rather than fixing the opposite
  edge. Stored interaction settings remain separate from temporary selection overrides.
- **Why:** Mac selection uses Control-Option; ordinary Command-drag remains separate. Positions are points and edge
  hit targets account for display backing scale.
- **Skin impact:** grouped skins can be positioned and scaled together. Windows desktop comparison remains pending.
- **Status:** emulated / partial (platform geometry)

#### SnapEdges and KeepOnScreen
- **Windows:** skins snap to screen edges and other skins; KeepOnScreen keeps a skin within the screen.
- **Mac:** snapping within 10 points of a screen edge (the full screen and the area below the menu bar / beside the Dock)
  or of a nearby skin. KeepOnScreen keeps the window on the screen it overlaps most, below the menu bar (the Dock area
  is allowed); a skin larger than the screen keeps its top-left corner visible. Even with KeepOnScreen off, a skin that
  ends up entirely off every screen (display unplugged) is brought back.
- **Why:** a window under the menu bar or off every screen could never be reached.
- **Skin impact:** none.
- **Status:** emulated

#### ClickThrough
- **Windows:** mouse detection off, clicks pass through; "Hold CTRL to temporarily disable".
- **Mac:** the window ignores the mouse entirely (no clicks, hover, tooltips or scrolling). Holding ⌘ or Control (the
  Mac's counterparts of Ctrl) while the pointer is over the skin lets the mouse reach it for as long as the key is
  held: ⌘-drag moves it, Control-click opens its menu, Control-Option-click selects it, and its mouse actions and hover
  work. A press made during the override keeps it until every mouse button is up, so a drag survives releasing the
  key. The keys and the pointer are read 10 times a second while a skin is click-through, so the override can take
  up to a tenth of a second to start; tooltips stay off. The saved setting does not change.
- **Why:** macOS delivers no event to a window that ignores the mouse, and watching keys pressed in other apps would
  need Accessibility; reading the current modifier keys needs no permission.
- **Skin impact:** none intended.
- **Status:** emulated

#### AlphaValue, OnHover and fades
- **Windows:** AlphaValue 0…255; menu and Manage transparency choices run from 0 % to 90 % in 10 % steps,
  plus ~100 % (`AlphaValue=1`); OnHover 0 nothing, 1 hide, 2 fade in, 3 fade
  out; FadeDuration (default 250 ms) for OnHover and `!ShowFade` / `!HideFade` / `!ToggleFade`.
- **Mac:** the menu and Manage popup share those choices. Opening a menu or Manage preserves custom alpha values;
  an unrepresented value leaves the popup unselected. Only alpha 1 selects ~100 %; alpha 0 remains fully invisible.
  See [skin settings](https://docs.rainmeter.net/manual/settings/skin-sections/#AlphaValue) and
  [Manage](https://docs.rainmeter.net/manual/user-interface/manage/). Judgment calls: OnHover=Hide also lets clicks pass through while the skin is hidden under the
  pointer (Fade out keeps its mouse actions); the pointer is polled every 100 ms so it also works for click-through
  skins; skins also fade in when loaded and fade out when unloaded (not on refresh); FadeDuration is clamped to
  0…10 000 ms.
- **Why:** the manual describes Hide and Fade out alike; a typo must not freeze a skin.
- **Skin impact:** none intended.
- **Status:** emulated

#### StartHidden and `Invisible` update rate
- **Windows:** the skin starts hidden; `!Show` shows it; with `Update=<visible> | Invisible <invisible>` (5.0), a hidden
  skin updates at `<invisible>` ms (`Invisible 0` pauses regular updates) unless `!ForceEnableVisibleMode 1` is active.
- **Mac:** the same (also from `DefaultStartHidden`). The Manage window marks a hidden skin and can show it
  ([§7.3](#73-menus-and-the-manage-window)).
- **Why:** —
- **Skin impact:** none.
- **Status:** identical

#### Positions (`WindowX` / `WindowY`, SavePosition, `!Move`, `!SetWindowPosition`, AutoSelectScreen)
- **Windows:** pixel positions on the virtual desktop; SavePosition saves drags; `!SetWindowPosition` takes `%`,
  `R` / `B`, `@N` and anchors; a skin's anchor (`AnchorX` / `AnchorY`, `!SetAnchor`) is stored with its position.
- **Mac:** points with the origin at the top-left of the primary display (the one with the menu bar), y growing
  downward — the same convention, in points. `!Move` values are clamped to ±1 000 000. With SavePosition off the
  position lasts for the session. A new skin without a saved or default position is cascaded from the top-left of the
  visible area. AutoSelectScreen decides which display the monitor variables without `@N` describe. Imported layout
  positions retain their expressions and anchors across save/reload, movement and resizing (see [Layouts](compat/layouts.md)).
  `!SetAnchor` changes the anchor around the current window-position point while preserving the position expressions.
  Initial commands reuse normal placement priorities; see [Dynamic anchors](compat/app.md#dynamic-anchors-setanchor).
- **Why:** macOS works in points (Retina).
- **Skin impact:** skins positioned for a specific Windows resolution can land elsewhere on a Retina Mac; KeepOnScreen
  keeps them visible. Layout anchors now remain effective when the skin changes size.
- **Status:** emulated / partial (Windows first-frame anchor timing remains unverified)

#### Position controls and Active skins
- **Windows:** Position provides Display monitor and From right/bottom and X/Y percentage switches. Manage has a
  Display monitor control and an Active skins list. Selecting a monitor writes `@N` and disables AutoSelectScreen;
  Use default removes `@N` (<https://docs.rainmeter.net/manual/user-interface/manage/>,
  <https://docs.rainmeter.net/manual/user-interface/context-menus/>).
- **Mac:** these entry points are available. Display monitor lists the default, virtual desktop and connected
  displays, plus automatic selection. Mode switches retain the current window position and its anchors/zoom;
  monitor choices transfer the screen-relative offset with the existing window constraints. Formulas survive a
  monitor-directive edit. With SavePosition off, representation edits do not commit a session-only drag.
  Manage's Display monitor control applies only to its selected active variant; X/Y remain actual desktop point coordinates.
  Active skins lists loaded config/INI paths, is disabled when empty, and only selects and scrolls to the file.
- **Why:** uses the existing coordinate and persistence paths, without new layout keys.
- **Skin impact:** display and relative-coordinate controls no longer require hand-editing a layout.
- **Status:** partial. Exact Windows submenu labels/order, menu conversion/rounding, SavePosition-off persistence,
  cross-screen KeepOnScreen timing and active-list sorting remain unverified; current verification is on macOS.

#### Display changes and visibility updates (`OnDisplayMetricsChangeAction`, `OnVisibilityChangeAction`)
- **Windows:** `[Rainmeter] OnDisplayMetricsChangeAction` (legacy alias `OnDisplayMetricsChange`) is an action; since
  Rainmeter 5.0 it runs when any display's layout, resolution or scaling changes, and `Update=<visible> | Invisible <invisible>`
  with `OnVisibilityChangeAction` controls visibility/occlusion update transitions.
- **Mac:** when displays are connected, disconnected, rearranged or change resolution, skins with a saved position are
  placed from it again (a skin returns to a display that comes back, including with SavePosition off unless moved in the
  current session, in which case the unsaved session position is preserved without writing to disk), then
  `OnDisplayMetricsChangeAction` / `OnDisplayMetricsChange` runs. Window occlusion detection drives `Invisible` update
  intervals and `OnVisibilityChangeAction`.
- **Why:** follows the 5.0 manual while preserving saved display placement.
- **Skin impact:** skins that computed their layout from `#SCREENAREAWIDTH#` without DynamicVariables and do not refresh
  in that action keep their layout until refreshed (as on Windows).
- **Status:** emulated

#### Safe Start
- **Windows:** Control+Shift held for one second at startup offers recovery; two crashes within five minutes also
  trigger an offer. Recovery saves `@Backup` and loads the bundled default layout without deleting skins
  (<https://www.rainmeter.net/changes-5.0/>, <https://docs-v5.rainmeter.net/manual/user-interface/>).
- **Mac:** a single native offer combines both triggers. A confirmed recovery first saves `@Backup`, commits an
  empty startup desktop, and loads the exact available variants of Deskset's default layout. Cancel continues normal
  startup. A backup or state-write error stops startup without loading the old desktop. Preferences and global
  options are preserved; missing default variants never select another INI or the first-launch Clock fallback.
- **Why:** a separate process records actual kernel exit status; ordinary exits, TERM/KILL and unfinished records
  do not count as crashes. See [Safe Start](compat/app.md#safe-start) for the platform limits.
- **Skin impact:** startup recovery retains skin files and a backup of the previous layout.
- **Status:** emulated / partial (Windows prompt details, counter-clearing, command precedence and missing defaults).

#### Restart and Focus
- **Windows:** Shift changes Exit to Restart and Refresh skin to Focus skin; `!Restart` and `/Restart` restart
  Rainmeter. Focus only brings a skin forward at its current z-position (<https://www.rainmeter.net/changes-5.0/>).
- **Mac:** native Shift context-menu alternates, the bang and same-user command routing are implemented. Restart
  uses all editor vetoes and waits for the old process to exit; cancellation, timeout or identity failure never
  launches a replacement. Focus keeps the running instance, frame, settings and level, including all five z-positions.
- **Why:** restart shares ordinary shutdown; focus consumes earlier pending restacks without changing LoadOrder.
- **Skin impact:** restart restores the saved desktop; focus does not refresh measures.
- **Status:** emulated / partial; see [Restart and Focus](compat/app.md#restart-and-focus-rainmeter-50) for cold-process,
  failure, hidden and multi-selection limits. The Windows legacy helper remains unmapped.

#### Rainmeter 5.0 features not implemented yet
- **Windows:** `Rainmeter.exe [!Launch][!Bang]` executes bangs right after launch, Manage exposes **Game mode**, and
  `#SETTINGSPATH#Crashes\` stores automatic crash dumps.
- **Mac:** these three features remain excluded / unimplemented on this branch. Debug, Safe Start, Restart/Focus,
  explicit target-first skin commands, compound skin selectors, the seven media-key SendKey names, `UITheme`, Settings
  reorganization, `OnVisibilityChangeAction`, `OnDisplayMetricsChangeAction`, `!Mouse:StartCapture` / `:StopCapture`,
  AudioLevel `OnAudioStartAction` / `:OnAudioEndAction`, and the Skin Packager ([§11.2](#skin-packager-create-rmskin-package))
  are implemented; see their compatibility limits.
- **Why:** excluded from this branch / macOS host model differences.
- **Skin impact:** use existing load and refresh operations instead of CLI `[!Launch]` or Game mode.
- **Status:** not supported

#### Sleep, displays asleep, other user sessions
- **Windows:** OnWakeAction runs "when Windows returns from the sleep or hibernate states".
- **Mac:** while the Mac sleeps, the displays sleep or another user's session is in front, skin timers stop and so does
  audio capture (no recording indicator). They resume with an immediate update; after a real sleep OnWakeAction runs
  at the end of that update. Skins hidden with `!Hide` keep updating and keep their audio capture.
- **Why:** energy; macOS reports display sleep and session switches separately from system sleep.
- **Skin impact:** time-based measures jump forward after the pause.
- **Status:** emulated

#### Focus (`OnFocusAction` / `OnUnfocusAction`)
- **Windows:** the skin "receives focus" when clicked and "loses focus" when something else is clicked.
- **Mac:** skin windows never activate Deskset (the app in front stays in front). A skin window takes keyboard focus only
  when it has OnFocusAction or OnUnfocusAction; the actions run as soon as macOS reports the change (see
  [§6.6](#66-actions-and-mouse) for the timing). Typing into a focused skin is swallowed.
- **Why:** non-activating panels are what Mac widgets use.
- **Skin impact:** none intended.
- **Status:** emulated

#### Blur and BlurRegion (`[Rainmeter]`), blur bangs
- **Windows:** "Set to 1 to enable Aero Blur on the Windows 7 operating system"; `!ShowBlur`, `!HideBlur`,
  `!ToggleBlur`, `!AddBlur` and `!RemoveBlur` change it. The manual adds that it "will not work on Window 8.1 or
  Windows 10", and Rainmeter 5.0 requires Windows 10 or later, so on current Windows these options and bangs have no
  visible effect.
- **Mac:** the same: `Blur` and `BlurRegion` are read and nothing is drawn; the five bangs are accepted, do nothing,
  and the rest of the action runs. They add no compatibility note and no log line. For a frosted background on the Mac,
  use the FrostedGlass plugin ([§10.7](#107-window-desktop-and-color-plugins-third-party)) or `MacGlass`
  ([§6.8](#68-deskset-extensions)).
- **Why:** matches Rainmeter 5.0 on Windows 10 and 11. Drawing the Windows 7 blur would make skins that still set
  `Blur=1` look different from what Windows users see today.
- **Skin impact:** none compared with current Windows; a skin designed on Windows 7 shows no blurred backdrop, as on
  Windows 10 and 11. Not compared on a Windows desktop.
- **Status:** identical

### 7.2 Mouse

#### Right click and the skin menu
- **Windows:** right-click opens the skin menu unless a RightMouse…Action is set; Ctrl+right-click always opens it.
- **Mac:** the same rules; a Control-click (the Mac's secondary click) and ⌘+right-click always open the skin menu.
- **Why:** Mac conventions.
- **Skin impact:** none.
- **Status:** identical

#### Middle, X1 and X2 buttons
- **Windows:** Middle / X1 / X2 mouse actions.
- **Mac:** mouse buttons 3, 4 and 5 run them. Trackpads have no such buttons.
- **Why:** —
- **Skin impact:** none.
- **Status:** identical

#### Scroll actions
- **Windows:** MouseScrollUp/Down/Left/RightAction once per wheel notch.
- **Mac:** wheel notches map one to one. Trackpad scrolling runs one action per 24 points of finger travel (at most 10
  per event) and none during momentum. Directions are physical — fingers moving up is "up" whatever the Natural
  Scrolling setting.
- **Why:** Windows skins expect discrete notches; Natural Scrolling would otherwise flip every skin.
- **Skin impact:** scroll-driven skins (volume, lists) feel like on Windows.
- **Status:** emulated

#### Hover while a button is held
- **Windows:** not described.
- **Mac:** MouseOver / MouseLeave are not updated while a mouse button is held; they are reported when it is released.
- **Why:** the engine treats a hover update as the end of a press.
- **Skin impact:** none.
- **Status:** emulated

#### Cursors (`MouseActionCursor`, `MouseActionCursorName`)
- **Windows:** a hand over meters with mouse actions; MouseActionCursorName takes Windows cursor names or `.cur` / `.ani`
  files from `@Resources\Cursors`.
- **Mac:** every built-in name has a cursor. HAND, TEXT, CROSS, NO, SIZE_WE and SIZE_NS are the macOS cursors, and so
  are SIZE_NWSE / SIZE_NESW on macOS 15 and later (the frame-resize cursors). HELP and BUSY (the arrow with a question
  mark or an hourglass), WAIT (an hourglass), PEN, UPARROW, SIZE_ALL, and the diagonal sizes before macOS 15 are drawn
  from SF Symbols in the style of the system cursors; BUSY and WAIT do not spin. `.cur` files in `@Resources\Cursors`
  are shown with their hot spot at 32 points (Windows' standard size; smaller images keep their size), with a sharper
  image on Retina displays when the file has one; the name is matched ignoring case and never contains a path. An
  `.ani` shows the first frame of its sequence, without animation. A name that is neither a built-in cursor nor a
  readable file shows the hand (judgment call). A Button meter shows the hand; a meter whose only mouse actions are
  MouseOverAction / MouseLeaveAction does not (judgment call).
- **Why:** macOS has public cursors only for some of the Windows ones; the rest are drawn to match. Animated cursors
  would need a timer swapping the cursor image.
- **Skin impact:** cursors look like their Mac counterparts rather than Windows', and animated cursors stay still.
- **Status:** emulated

#### Tooltips
- **Windows:** ToolTipText / ToolTipTitle, ToolTipIcon, ToolTipType (balloon), ToolTipWidth; ToolTipHidden in
  `[Rainmeter]`.
- **Mac:** Deskset draws the tooltips with the macOS tooltip material and font, one area per meter. The title is bold
  on its own line (never wrapped) with the ToolTipIcon before it — Info, Warning, Error, Question and Shield as SF
  Symbols in their usual colors, or an icon file (`.ico` or any image macOS reads; relative paths start in the skin's
  folder) — and the icon only appears with a title, as the manual requires. The text wraps at ToolTipWidth, counted in
  points (pixels at 100% on Windows). ToolTipType=1 draws a balloon whose stem points at the pointer, above it near the
  bottom of the screen. A tooltip appears below the pointer half a second after it comes to rest over a meter (sooner
  when moving straight from another tooltip; a value set for all apps with `defaults write -g NSInitialToolTipDelay`
  still wins), stays while the pointer stays over that meter, and goes on a press, a scroll or leaving the meter. It
  shows whichever app is in front. No tooltips for hidden meters, hidden containers' content, click-through skins or
  ToolTipHidden=1. `%1`, `%2`… in tooltips use the manual's forced format (AutoScale=1, no decimals) on every meter
  type (judgment call).
- **Why:** AppKit's own tooltips show plain text only.
- **Skin impact:** tooltips look like Mac tooltips; balloons and icons follow the macOS style, not Windows'.
- **Status:** emulated

### 7.3 Menus and the Manage window

#### Skin context menu and custom actions
- **Windows:** ConfigName opens the current config folder; the root config submenu lists its skins. Variants,
  Settings (Position, Transparency, Hide on hover, Draggable, Click through, Keep on
  screen, Save position, Snap to edges…), Manage, Edit, Refresh, Unload, custom skin actions (`ContextTitleN` /
  `ContextActionN`, up to 25; a submenu when more than 3).
- **Mac:** the full ConfigName opens that config folder. Select skin, custom actions (same rules; `!SkinCustomMenu`
  shows only them), Variants, a submenu named after the current root config, Settings (Position, Zoom,
  Transparency, On Hover, Draggable, Click Through, Keep on Screen, Snap to Edges, Save Position, Favorite), "Compatibility Notes
  (n)" when there are any, Manage Skin…, Edit Skin… (the Skin Studio), "Edit in <app>" when a code editor app is chosen
  in Settings ▸ Editor, Refresh Skin, Open Skin Folder, Unload Skin.
  FadeDuration and Load Order are set in the Manage window; StartHidden and AutoSelectScreen only through `Default…`
  options and bangs. Zoom, Position, Transparency, On Hover and window-setting checkboxes target the selected group;
  mixed values are unchecked. ConfigName always opens the clicked skin's folder; the root submenu includes only
  that root and loads the chosen INI without toggling it off. Missing targets do not load another variant.
  Refresh Skin and Unload Skin also apply to that group, clearing selection as its instances stop.
  See [context menus](https://docs.rainmeter.net/manual/user-interface/context-menus/).
- **Why:** Mac menu conventions.
- **Skin impact:** none.
- **Status:** emulated

#### Main menu (the tray menu)
- **Windows:** the notification-area icon's menu; `!TrayMenu` opens it.
- **Mac:** the menu bar icon's menu (Manage Skins…, Skins, Favorites, Layouts, loaded skins, Refresh All, Install Skin…, Open Skins
  Folder, Debug, Launch at Login, About, Help, Quit — omitting the standalone Open Log item, matching Rainmeter 5.0); Help opens the
  Compatibility documentation. Settings uses User interface (`Language`, `Theme` [`UITheme=0|1|2`]), General (`Launch at Login`, automatic update checks after a 5-minute startup delay with `DisableAutoUpdate` / `DisableVersionCheck` sync and cancelled-version skip), and Skins (`Skins folder`, `Default zoom`, `Force`, `Disable dragging`). When skins are selected, `Draggable`, `Click Through` and `Keep on Screen` lock in the skin menu. New fades smoothly interpolate from current alpha.
  [Rainmeter manual](https://docs.rainmeter.net/). `!TrayMenu` pops it up at the pointer. macOS may hide menu bar icons
  (System Settings → Menu Bar): opening Deskset again from Finder, Spotlight or Launchpad shows the Manage window, and
  so does the first launch. A second copy of Deskset hands the files it was opened with to the running one and quits.
- **Why:** macOS lets users hide menu bar items.
- **Skin impact:** none.
- **Status:** emulated

#### Favorites and skin discovery
- **Windows:** Favorite is available in Manage for an active skin and in the skin's Settings menu; the main
  Favorites submenu provides shortcuts. See [Manage](https://docs.rainmeter.net/manual/user-interface/manage/)
  and [context menus](https://docs.rainmeter.net/manual/user-interface/context-menus/).
  [Rainmeter 5.0](https://www.rainmeter.net/changes-5.0/) checks for changes when opening menus, switching to Manage
  and activating configs.
- **Mac:** Manage, Widget Library cards and Settings offer Favorite for config/INI variants (active-skin settings require the running file; Widget Library cards can star/unstar unloaded variants directly). Saved config/INI shortcuts appear between
  Skins and Layouts, show their loaded state and survive unload/restart. The submenu is disabled when empty; missing
  files are hidden. Local layouts preserve favorites. Menus, Manage entry/focus/Skins-tab selection and config
  activation discover additions, removals and variants without reloading running skins.
- **Why:** shortcuts use local application preferences, independently of window and layout settings.
- **Skin impact:** copied skins and added variants become available without Refresh All.
- **Status:** partial. Favorite's precise Windows variant scope, menu hierarchy/order, empty state, active-item
  click and layout persistence remain unverified; see [details](compat/app.md#favorites-and-skin-discovery).

#### New skin and templates
- **Windows:** Manage's Create new skin button starts a root config; the folder context menu creates items within
  that folder. The New skin tab adds folders, a root `@Resources` folder and UTF-16 skin files from a selected template.
  Only items created in the current dialog can be renamed or deleted. The Template tab saves, edits and deletes named
  templates; closing the dialog refreshes the application and all skins. The default template is `NewSkin.template`
  in the settings folder (<https://docs.rainmeter.net/manual/user-interface/manage/new-skin/>,
  <https://docs.rainmeter.net/manual/settings/>).
- **Mac:** the folder-plus button beside Active skins and the folder context entry open the same two-tab dialog.
  Its tree includes empty folders and `@Resources`. New files have a UTF-16LE BOM; template text is copied literally.
  Existing files are not overwritten, and session-created files remain editable after an editor's atomic save.
  Rename and Delete first resolve Save/Discard/Cancel in matching built-in editors; cancellation or a failed save
  stops the operation. Delete moves items to the Trash. Closing refreshes once; quitting closes without refreshing.
  The default is created lazily with a minimal INI skeleton; named templates live in `Templates` under Settings.
- **Why:** naming uses native macOS sheets and deletion uses the Trash. External editors retain control of their
  own unsaved buffers.
- **Skin impact:** new folders and files become available through Manage after the dialog closes; editing a newly
  created INI does not load its skin.
- **Status:** emulated. Exact Windows naming prompts, starter text, named-template storage and Template Save's
  initial content are not specified by the manual; those details and unusual error cases remain unverified.

#### Manage skin metadata (`[Metadata]` and `Add metadata`)
- **Windows:** Manage's Skins tab displays the selected `.ini` file's `[Metadata]` values (`Name`, `Author`,
  `Version`, `License` and `Information`, with `|` rendered as a line break in `Information`), and offers an
  `Add metadata` link when the selected `.ini` file has no `[Metadata]` section so a blank `[Metadata]` section with
  the five standard keys (`Name`, `Author`, `Information`, `Version`, `License`) is added to the file
  (<https://docs.rainmeter.net/manual/user-interface/manage/>,
  <https://docs.rainmeter.net/manual/skins/metadata-section/>).
- **Mac:** when a selected `.ini` file has no `[Metadata]` section, Manage shows `This skin has no [Metadata] section.`
  with an `Add metadata` link button; once a `[Metadata]` section exists with blank values, Manage shows
  `This skin has no metadata values.` without the button. Clicking `Add metadata` first commits any matching built-in
  editor buffers, then atomically inserts `[Metadata]` with empty `Name=`, `Author=`, `Information=`, `Version=` and
  `License=` lines while preserving the file's encoding, BOM, line endings and symlink target, and adopts the updated
  text in open editor sessions without opening an editor or reloading the running skin.
- **Why:** native macOS Manage detail pane and atomic INI writer coordinated with the built-in editor.
- **Skin impact:** adding metadata writes only the `[Metadata]` section when absent and does not alter existing
  sections, comments or active skin state.
- **Status:** emulated; macOS self-tests cover encoding, line-ending, symlink and editor synchronization cases.
  Exact Windows placement and blank-line formatting when `[Metadata]` is inserted remain unverified on a Windows
  desktop.

#### About (Log, Skins, Plugins, Version)
- **Windows:** four About tabs for logs, active skin values, installed plugins and version/paths
  (<https://docs.rainmeter.net/manual/user-interface/about/>).
- **Mac:** Debug uses a standalone 5-tab native window (`Log` showing initial 50 messages with SF Symbol severity icons;
  `Skins` showing Measures, Variables, Meters and Watch with `Edit measure`/`Edit meter`/`Edit variable` jumps and `⌘R`/Ctrl-R/F5 refresh;
  `Plugins` excluding promoted 5.0 built-in measures; `Display`; and `Network` containing **Reset statistics**), while **About** lives on the `About Deskset` pane inside the Settings window (opened from the app/menu bar/skin menus and `[!About Version]`; `[!About]` with no argument or diagnostic tab names opens `Debug`). Holding Shift in the menu bar panel switches `Quit Deskset` to `Restart Deskset`. Settings → Debug & Log also provides a **Developer mode** toggle (on by default) to hide developer actions from skin context menus unless Option is held when right-clicking.
  `UITheme` (`0`, `1`, `2`) applies live across windows, alerts, menus and skin tooltips.
  Log starts with 20 recent entries, adds new messages at the top, filters only future messages, clears only the panel
  and copies selected message text with Command-C. The existing 2,000-entry history limit also bounds this panel.
  Skins shows live measure ranges/numbers/strings and user variables, with disabled/paused highlighting and complete
  clipboard copies of values truncated for display. Plugins lists registered built-in implementations with the Deskset
  version marked `(bundled)` and author `jokyme`. All listed implementations update with the app; external plugins are
  not currently supported. Version copies the actual version/build/architecture and paths; build date is unavailable.
- **Why:** macOS UI and clipboard conventions, existing log limits and built-in plugin implementations.
- **Skin impact:** Windows DLL metadata is unavailable. Unknown `!About` tabs fall back to Log; Measures selects Skins.
- **Status:** partial; macOS tests cover these behaviors. Windows desktop comparison of edge cases remains pending;
  See [Debug and About](compat/app.md#debug-and-about) for details (Windows desktop comparison remains pending).

#### Persistent file logging
- **Windows:** `Logging` defaults to `0` and settings are saved automatically. Start logging enables file output;
  Stop logging retains the file; Delete log file stops output and deletes the file
  (<https://docs.rainmeter.net/manual/settings/rainmeter-section/#Logging>,
  <https://docs.rainmeter.net/manual/settings/>, <https://docs-v5.rainmeter.net/manual/user-interface/debug/>).
- **Mac:** Debug's Log file menu saves `Logging=1` or `0` immediately and applies it before startup file logging.
  Disabled logging neither creates nor rotates the file; the in-memory log remains available. Stop drains queued
  writes and keeps the file. Delete stops output and closes the handle before removal; a removal failure is reported
  and leaves logging disabled across restart. Ordinary layouts retain local Logging, including default `0` when
  the key is absent.
- **Why:** file output follows the saved global option.
- **Skin impact:** restarting Deskset preserves the file-logging choice; Stop retains existing logs.
- **Status:** emulated. Windows file-error behavior and backup-layout global-setting exceptions remain unverified;
  see [details](compat/app.md#persistent-file-logging).

#### A loaded skin that is hidden (Manage window)
- **Windows:** the Manage window lists the active skins with their Coordinates, Position, Load order, Transparency and
  other settings; the manual describes no sign there that a skin is hidden by `!Hide` or StartHidden. `!Show` shows
  it again.
- **Mac:** a loaded skin hidden by a skin action (`!Hide`, `!HideFade`, `!Toggle`, their group forms, a bang from
  another skin) or by StartHidden is marked: a crossed-out eye on its row, the status "Loaded, hidden", and a notice
  that it is loaded and running but off the desktop, with a Show button that shows it as `!ShowFade` does (Show is in
  the row's menu too). Typing coordinates for a hidden skin moves it out of sight, and a hint under the coordinates
  says it is still hidden. Show changes no setting: a skin that hides itself can hide again (the Stationery Spectrum
  strip with Hide When Idle, the next time it goes quiet), and StartHidden hides it again at its next load.
- **Why:** a skin that hid itself, for example while it has nothing to show, looked lost: no window, no menu, and
  moving it did not bring it back.
- **Skin impact:** none.
- **Status:** Mac-only

#### The default skins and the first launch
- **Windows:** Rainmeter comes with its illustro skins, loaded when it is first installed.
- **Mac:** Deskset's own original skins, the Stationery suite, are copied into the Skins folder at the first launch
  and again when a newer Deskset brings new ones (the old copy goes to `Backups`; settings the user changed in
  `@Resources/Variables.inc` are carried over, while values the old version shipped give way to the new defaults).
  Deskset 0.1's example skins (root config `Deskset`) stay where they are. On the very first launch the skins listed
  in `FirstRun.ini` beside the default skins load at their places (points from the top-left of the main display's
  visible area): Clock, Calendar, Weather and System; without it, the Clock alone. `#SETTINGSPATH#Stationery.inc` is
  made when missing, so the default widgets can save what the user types (`!WriteKeyValue` writes only into a file
  that exists).
- **Why:** a first desktop without permission prompts; settings and content that survive upgrades.
- **Skin impact:** none; any skin may include and write `#SETTINGSPATH#Stationery.inc`.
- **Status:** emulated

### 7.4 Config and app bangs

#### When `!Refresh`, `!ActivateConfig`, `!DeactivateConfig` and `!ToggleConfig` happen
- **Windows:** the manual does not say when during an action a skin is loaded, unloaded or refreshed.
- **Mac:** on the next turn of the app's run loop, after the action that asked for them has finished (a skin that
  refreshes itself in OnRefreshAction, or two skins refreshing each other, never recurse). Bangs of the same action
  addressed to a config that is about to load wait for it: `[!ActivateConfig X][!Move 10 10 X]` moves the new X. A
  skin cannot reload or unload itself from its OnCloseAction.
- **Why:** judgment call for robustness.
- **Skin impact:** none observed.
- **Status:** emulated

#### `!ActivateConfig` for a config that already runs that file
- **Windows:** Rainmeter 5.0 brings an activated loaded skin forward at its current z-position
  (<https://www.rainmeter.net/changes-5.0/>). Omitting File still selects the next INI variant.
- **Mac:** the same running variant is focused without reload, update or warning. Case-insensitive comparison,
  missing-file fallback and next-variant selection remain; another variant still replaces the running instance.
  Refresh, ToggleConfig, Manage and ordinary variant menu behavior are unchanged.
- **Why:** repeated activation must preserve measures and avoid self-activation reload loops.
- **Skin impact:** use `!Refresh` when a reload is required.
- **Status:** emulated (see [Restart and Focus](compat/app.md#restart-and-focus-rainmeter-50)).

#### `!RefreshApp` and Refresh All
- **Windows:** refreshes Rainmeter and all skins.
- **Mac:** re-reads the Skins folder, decodes images and reads every `@Resources/Fonts` folder again, and refreshes every
  skin; the app itself is not restarted.
- **Why:** —
- **Skin impact:** none.
- **Status:** emulated

#### Layouts (`!LoadLayout`)
- **Windows:** [Manage → Layouts](https://docs.rainmeter.net/manual/user-interface/manage/#LayoutsTab) saves and loads
  config settings. Normal loads preserve selected previous global options, apply other target options, and save
  `@Backup` after close actions. Loading `@Backup` leaves it unchanged and ignores its wallpaper.
- **Mac:** Save, Load, Delete, Edit, empty layout, exclude unloaded skins and include wallpaper are available in Manage.
  Layouts use `Layouts/<name>/Rainmeter.ini`: UTF-16 LE BOM for nonempty exports, zero bytes for empty layouts. Empty
  clears/disables the other save options. Overwrite requires confirmation; manual Save cannot replace `@Backup`.
  Saving without a picture keeps an existing wallpaper and other folder files. Delete moves the folder to the Trash.
  Unknown config keys and missing configs are retained; skin files are not copied. Equal LoadOrder values use INI
  section order. The status menu, `!LoadLayout`, `!Manage Layouts`, package application and their executable commands
  share the coordinator. An empty layout remains empty after restart; local application preferences stay unchanged.
  Ordinary loads retain local `Logging`, including its effective default `0` when absent or empty.
  [OnCloseAction](https://docs.rainmeter.net/manual/skins/rainmeter-section/#OnCloseAction) cleanup and supported
  cross-config/UI/system/open actions run as skins close sequentially in config-name order, before `@Backup` is
  saved. Late retired requests are discarded; `!LoadLayout`, `!RefreshApp` and `!Quit` wait in FIFO order until the
  current layout finishes. Loading `@Backup` neither replaces it nor applies its wallpaper.
- **Why:** raw `[Rainmeter]` and `[TrayMeasure]` metadata is retained. Normal loads merge the specified preserved
  global values; `@Backup` restores its raw values. `DefaultZoom`, `ForceDefaultZoom` and `SelectedColor` drive zoom
  and selection. Local Mac editor/update preferences remain separate; unsupported Windows global/tray options have
  no runtime effect.
  The primary display's picture keeps its original encoding under `Wallpaper.bmp`; normal loads apply it to every
  display with current scaling options. Dynamic/per-display/Spaces wallpaper settings are not serialized.
  Windows variant enumeration is filesystem-dependent; Deskset uses deterministic alphabetical order without a
  universal numeric/Unicode ordering guarantee. Cross-config deactivation retains the existing fade timing.
  No Windows desktop parity run is claimed. Details: [Layouts](compat/layouts.md).
- **Skin impact:** installed layouts can arrange compatible skins automatically; unsupported skins/plugins remain
  unsupported. Missing targets are rejected before closing; later load failures restore the previous skin session.
- **Status:** emulated / partial (global settings, wallpaper and filename portability); Windows comparison of
  backup-layout global-setting exceptions remains pending.

#### Other host bangs
- **Windows:** `!SetClip`, `!SetWallpaper`, `!Play` / `!PlayLoop` / `!PlayStop`, `!Manage`, `!About`, `!EditSkin`,
  `!Quit`, `!ResetStats`, `!SetAnchor`.
- **Mac:** `!SetClip` sets the pasteboard; `!SetWallpaper` sets the picture of every display (Tile is shown unscaled like
  Center — macOS cannot tile); `!Play` plays one sound at a time; `!Manage` opens the Manage window on the named config;
  `!About Log` opens the log; `!EditSkin` opens the file in the text editor; `!Quit` quits after the current action.
  `!ResetStats` clears cumulative network statistics synchronously; `!SetAnchor` changes the anchor while preserving
  the position expressions (see [Dynamic anchors](compat/app.md#dynamic-anchors-setanchor)).
- **Why:** native host services and point-based window geometry.
- **Skin impact:** skins can change anchors without refreshing.
- **Status:** emulated / partial (initial anchor timing)

#### Running programs and opening files (`["…"]`)
- **Windows:** `["program.exe" args]` runs a program; a URL or file opens with its default handler.
- **Mac:** URLs open in the default browser; existing files and folders open with their default app; a Mac `.app` given
  files as arguments opens them (how skins open their settings in `#CONFIGEDITOR#`), other arguments are dropped. A
  Windows program or path that does not exist on the Mac does nothing and is logged ("Windows programs are not
  supported").
- **Why:** `.exe` files cannot run on macOS.
- **Skin impact:** launcher skins pointing at Windows programs (Chrome, Notepad, Explorer paths) need their targets
  changed to Mac apps or URLs.
- **Status:** partial

### 7.5 `Deskset --render` (for skin authors and testing)

#### Rendering a skin to a PNG
- **Windows:** no counterpart.
- **Mac:** `Deskset --render Skin.ini --out x.png [--updates N] [--interval ms] [--scale S] [--background R,G,B[,A]]
  [--appearance light|dark|system] [--dark] [--clock-hours 12|24|system] [--first-weekday 0-6|system]
  [--temperature-unit C|F|system] [--clock ISO8601|UNIX] [--time-zone ID] [--seed N] [--data FILE|JSON]
  [--state out.json] [--color-space device|srgb] [--locale ID|system] [--languages LIST|system]
  [--accent-color R,G,B[,A]|system] [--wallpaper FILE] [--at X,Y] [--screen WxH|system] [--skins-dir DIR]` loads the
  skin without a window, runs N updates (default 2, 1 000 ms apart), draws it at scale S (default 2) in the Light
  appearance with a 24-hour clock, weeks from Sunday and °C (or the ones asked for; `system` is the Mac's own) and
  prints compatibility notes and log lines. `--wallpaper` stands in for the desktop picture (Chameleon samples it; the
  part under the skin is drawn behind it) on a screen of 1512 × 982 points (1920 × 1080 with `--clock`; `--screen`
  gives another), with the skin's top-left corner at `--at` (default 0,0); without it, `--background` stands in for a
  desktop of that color. With a stand-in desktop the skin sees that one screen. `--clock` runs the skin in virtual time from the given moment: update i
  is at the given time plus i intervals, in UTC unless `--time-zone` names another zone (`--time-zone` alone changes
  only the zone); `!Delay`, ActionTimer and other timers run at their own virtual times and nothing waits in real
  time. The files of its own tree (QuotePlugin, FolderInfo, FileView, WebParser `file://`) are read as fixtures, and
  so are those of the render's settings folder, of the `--data` file's folder and of the `--wallpaper`'s; work that reaches further (other
  folders such as a Downloads folder, the network, programs, live system state) runs for real, gets up to one interval
  to come back, and is listed on stderr as not verifiable, as is every service the skin reads that nothing stands in
  for (the system data, battery, sensors, players, audio, Wi-Fi, the front window, system colors, the Trash). With
  `--clock` the rest of the skin's world is fixed too: the en_US_POSIX locale (day names, `%Z`, `locale-date`, the
  weather's `Units=Auto`), English as the preferred language (legacy ANSI files read in code page 1252), macOS's blue
  accent (`#MACACCENTCOLOR#`) and one 1920×1080 screen (`#SCREENAREAWIDTH#`, `#WORKAREAHEIGHT#`…), unless `--locale`,
  `--languages`, `--accent-color` or `--screen` give others (`system`: the Mac's; without `--clock` these are the
  Mac's, except the screen of a stand-in desktop). `--seed` makes its random numbers (Calc `Random`, QuotePlugin, Lua `math.random`, `os.tmpname`…) the same
  in every run, and the render runs with Swift's deterministic hashing, so the order of sets and dictionaries is the
  same too. The image is drawn in the device RGB space; `--color-space srgb` draws it
  into an 8-bit premultiplied sRGB bitmap instead (the space reference images are compared in). Development builds
  also take `--legacy`: a frozen copy of the renderer measures and draws the skin (the reference the renderer is
  compared with, byte for byte, while its code moves); release builds reject it. Window, config and
  app bangs are ignored, mouse actions
  never run, and nothing asks for a permission: no audio is captured, since only skins in skin windows capture
  (`DESKSET_AUDIO_DEMO=1` feeds a generated signal), players look closed (`DESKSET_NOWPLAYING_DEMO=1` fakes a playing
  track, `=refused` a running Music that refused Automation; its covers, like the ones `--data` gives, are kept in `Caches` in the render's settings folder, never in the
  app's cache). FrostedGlass blur is not visible in the image, MacGlass is drawn as a stand-in
  ([§6.8](#68-deskset-extensions)), and WebParser's `file://` limit to the Skins and settings
  folders ([§11.1](#111-webparser)) applies in the app only. `Deskset --help` (or `-h`) lists every command-line mode;
  an unknown `--` option prints that list and exits with status 2 instead of starting the menu bar app.
- **Why:** repeatable screenshots without prompts or a visible screen.
- **Skin impact:** none (developer tool).
- **Status:** Mac-only

#### Rendering with given data (`--data`, `--state`)
- **Windows:** no counterpart.
- **Mac:** `--data` gives what the skin reads about the Mac, as a JSON object (or the path of a file holding one;
  paths inside are relative to that file's folder; an event script is read for its `data` object). A key that is not
  given leaves that part live; `null` means there is none:
  - `system`: a list of frames (or `{"frames": […]}`, or one frame, or the path of a file with them), one per update
    — frame 1 for the first update, then the next before each update, the last one staying. A frame gives any of
    `cpu` (`[whole, core 1, core 2…]`, 0–100), `memory` (`physicalTotal`, `physicalUsed`, `swapTotal`, `swapUsed`,
    bytes), `network` (`{"en0": {"received": …, "sent": …}}`, cumulative bytes), `bestInterface`, `disks`
    (`{"/": {"total", "free", "available", "label", "kind"}}` by mount point), `uptime` (seconds), `processes`
    (`[{"name", "pid", "cpu": share of the whole Mac 0–100, "memory": bytes}]`: Process, UsageMonitor, AdvancedCPU,
    PerfMon), `sysInfo` (`{"COMPUTER_NAME": "…", "IP_ADDRESS:1": "…"}`), `cpuFrequency` (Hz) and `graphicsAdapter`; a
    frame keeps what it leaves out from the one before. With `system` given, nothing of these comes from the Mac: a
    reading no frame gives is 0, empty or unknown.
  - `battery`: `{"level", "charging", "onAC", "timeRemaining"}` (minutes); `null`: a Mac without a battery.
  - `sensors`: `{"cpu": 52.4, "fan.1": {"value", "min", "max", "label"}, "thermal": 0–3, …}` by MacSensors key; a
    sensor left out is one this Mac does not have.
  - `nowPlaying`: `{"player": "music"|"spotify", "state": "playing"|"paused"|"stopped", "artist", "title", "album",
    "position", "duration", "cover": image file, "volume", "shuffle", "repeat": "off"|"one"|"all", "rating"}`;
    `null`: every player closed.
  - `audio`: `{"frames": [{"rms": [l, r], "peak": [l, r], "bands": [[…], […]], "fft": …}], "deviceName",
    "sampleRate", "channels"}` (or the path of a file): the levels every AudioLevel parent reports, 0–1 before its
    gains, one frame per update; a single value or list stands for every channel. `null`: no audio device.
  - `weather`: the path of a MET Norway locationforecast 2.0 response (as the service receives it), or
    `{"forecast": path, "location": [lat, lon] | null, "status": 200}`; `null`: offline. The render's skin counts as
    live; `Location=auto` is the forecast's own point unless `location` says otherwise, and `Location=timezone` the city
    of the skin's time zone (`--time-zone`).
  - `wifi`: `{"ssid", "rssi", "transmitRate", "encryption", "auth", "phy", "networks": [...]}`; `null`: no Wi-Fi.
  - `desktopImage`: the desktop picture (Chameleon `Type=Desktop`, the Registry's Wallpaper); `null`: none.
  - `programs`: `{"part of a command line": "its output" | ["line", …]}`: RunCommand starts no program; each one
    ends at once with the output of the longest entry its command line contains (none: no output), and the skin's own
    file writes (`!WriteKeyValue`…) go to a copy of its files.
  - `trash`: `{"count": 3, "size": 2048}` (bytes; `"size": null`: it cannot be read) or a count: every RecycleManager
    reading; `null`: an empty Trash. (A Deskset addition.)

  With `--clock` and `--seed` as well, the render is the same on every run and on every Mac, except what it lists as
  not verifiable and the few things still read from the Mac (SysColor's colors, FileView's date format, the fonts
  installed). A mistake in the data names the key and
  stops the render. `--state` writes what the skin ended up with (its size; each measure's value, string and whether
  it is disabled or paused; each meter's frame, visibility and text; its variables) as JSON. The x86_64 build under
  Rosetta draws the edges of text and shapes slightly differently from the arm64 one (a few levels of 255 per
  channel), and trigonometric functions may differ in the last digit, so compare the two with `--state` rather than
  byte for byte.
- **Why:** repeatable renders for comparing the drawing code with itself, on any Mac and without reaching the network,
  a player or a permission.
- **Skin impact:** none (developer tool).
- **Status:** Mac-only

#### Measuring what a skin costs (`--benchmark`)
- **Windows:** no counterpart.
- **Mac:** `Deskset --benchmark Skin.ini… [--seconds N] [--warmup N] [--scale S] [--appearance light|dark]
  [--skins-dir DIR]` runs each skin without a window at its own `Update` rate, drawing its picture after every update
  as a skin window does, and prints the time of an update and of a drawing and the CPU time of the main thread and of
  the process (in percent of one core). Nothing asks for a permission: `DESKSET_AUDIO_DEMO=1` gives visualizers the
  demo signal. What Core Animation and the window server do afterwards is not included.
- **Why:** comparing a skin's cost before and after a change without opening windows.
- **Skin impact:** none (developer tool).
- **Status:** Mac-only

---

## 8. Lua scripting

In short: `Measure=Script`, inline Lua (`[&Script:Function()]`) and the whole SKIN / SELF / Measure / Meter API
work with the reference Lua 5.1.5 (its sources unmodified; a few library functions are removed or replaced at run
time, see below), so scripts behave as on Windows. The differences are safety restrictions, Mac
paths and a few functions that have no Mac meaning. Details: [`compat/lua.md`](compat/lua.md).

#### Lua version and one state per Script measure
- **Windows:** Lua 5.1; each Script measure has its own instance; globals are not shared.
- **Mac:** Lua 5.1.5 built from its unmodified sources (the removed and restricted functions below are replaced at run
  time; the pattern functions are a modified copy of Lua's own code with a recursion limit); one `lua_State` per
  Script measure, created on load, closed on refresh / unload.
- **Why:** same language version.
- **Skin impact:** none.
- **Status:** identical

#### Available libraries and removed functions
- **Windows:** the standard libraries without `require`, `os.exit`, `os.setlocale`, `io.popen`, `collectgarbage`
  and external compiled libraries; `debug`, `setfenv`, `getfenv`, `coroutine` are available.
- **Mac:** the same removals, plus `module` / the `package` library, `debug.sethook`, `newproxy`,
  `debug.getmetatable`, `debug.setmetatable`, `debug.getregistry`; `getmetatable(file)` returns `false`.
- **Why:** these could attach code to garbage collection or remove the time limit, which would let a script freeze
  the app (judgment call).
- **Skin impact:** rare advanced scripts get "attempt to call a nil value" (logged).
- **Status:** partial

#### Functions restricted for memory safety
- **Windows:** stock Lua 5.1 trusts the script completely (`debug.setfenv`, `debug.setlocal`, precompiled bytecode
  in `loadstring`, unbounded pattern recursion).
- **Mac:** `debug.getfenv` / `setfenv` only for Lua functions and threads; `debug.setlocal` does not touch C
  functions or hidden loop variables; `loadstring` / `load` / `dofile` / `loadfile` / ScriptFile accept text only
  ("binary (precompiled) chunks are not supported"); string patterns support up to 256 captures, are limited to 600
  nested levels ("pattern too complex") and obey the time budget.
- **Why:** a downloaded skin must never crash the app or run native code in it.
- **Skin impact:** none for ordinary scripts; scripts shipped as precompiled bytecode do not run.
- **Status:** partial

#### ScriptFile
- **Windows:** a relative or full path; variables allowed.
- **Mac:** the same; `\` separators and case differences are handled; files over 16 MB or not regular files are not
  read; a missing file gives a compatibility note and the values 0 / "".
- **Why:** skins are written on case-insensitive Windows with `\` paths.
- **Skin impact:** none.
- **Status:** identical

#### Script file encoding
- **Windows:** earlier releases required UTF-16 for Unicode scripts; Rainmeter 5.0 added UTF-8 BOM support alongside ANSI and UTF-16.
- **Mac:** decoded like `.ini` files (UTF-8 with or without BOM, UTF-16, UTF-32, else ANSI) and passed to Lua as
  UTF-8; a first line starting with `#` is ignored.
- **Why:** Lua sees text as UTF-8 either way; accepting UTF-8 is a leniency.
- **Skin impact:** UTF-8 scripts that show garbled text on Windows show the intended text on the Mac.
- **Status:** emulated

#### Text exchanged with the skin
- **Windows:** strings are UTF-8 on the Lua side.
- **Mac:** the same; a Lua string that is not valid UTF-8 (e.g. read from an ANSI file) is shown as Windows-1252
  instead of replacement characters (judgment call).
- **Why:** ANSI data files are common.
- **Skin impact:** accented Latin characters from ANSI files display correctly.
- **Status:** identical

#### Main chunk and `Initialize()`
- **Windows:** Initialize runs once when the skin is activated or refreshed, even if the measure is disabled; the
  global scope runs during initialization; a ScriptFile changed by `!SetOption` gets its Initialize called.
- **Mac:** the main chunk runs when the skin loads; Initialize runs at the Script measure's turn in the first update
  (even when disabled, paused or `UpdateDivider` is negative), or earlier if a `!CommandMeasure` reaches the script
  first. Bangs issued while loading run right after Initialize.
- **Why:** the manual does not say where in the first update Initialize runs (judgment call).
- **Skin impact:** none for skins that work on Windows.
- **Status:** identical

#### `Update()` and the measure values
- **Windows:** return nothing / a number / a string / both; the measure honours Disabled, UpdateDivider and measure
  bangs; the value is reset when an error occurs; NumOfDecimals etc. apply to bound meters.
- **Mac:** the same. A returned number has no separate string (meters format it; `[Script]` shows it with up to 5
  decimals, not Lua's `%.14g`); `true` / `false` count as 1 / 0; tables, functions and nil are ignored; a runtime
  error resets the values to 0 and "".
- **Why:** manual plus the inline-Lua rule for booleans.
- **Skin impact:** none expected.
- **Status:** identical

#### MinValue / MaxValue of a Script measure
- **Windows:** measures that cannot know their range use the smallest and largest values seen.
- **Mac:** Script measures are treated that way unless MinValue / MaxValue are set (judgment call).
- **Why:** a script cannot declare its range.
- **Skin impact:** a Bar bound to a script without MaxValue fills relative to the largest value seen.
- **Status:** emulated

#### Deprecated API (`PROPERTIES`, `GetStringValue()`, `GetValue()`, `tolua.cast`, `SetText`)
- **Windows:** deprecated; `PROPERTIES` and global `GetStringValue()` / `GetValue()` remain supported only for legacy non-Unicode scripts under `SyntaxVersion=1` (disabled under `SyntaxVersion=2` or when the script file starts with a Unicode BOM).
- **Mac:** matches that rule (`PROPERTIES` filled from the measure's options and global `GetValue()` / `GetStringValue()` fallbacks run only when `SyntaxVersion < 2` and the script file has no UTF-8/UTF-16 BOM; `tolua.cast(x)` returns `x`, `Meter:SetText(t)` = `!SetOption Meter Text t`). Note: Deskset also keeps `string.uc*` available to BOM-less scripts as a backward-compatible superset.
- **Why:** keeps old scripts working (judgment call on the exact old behaviour).
- **Skin impact:** none expected.
- **Status:** emulated

#### `SKIN:Bang()`
- **Windows:** the bang runs "when control is returned from the script"; `!Delay` is not supported in Lua.
- **Mac:** bangs are queued and run in order after the outermost Lua call returns; each parameter stays whole;
  numbers use Lua's format, booleans become 1 / 0; a single string is run as an action (a bare URL or file as
  `["…"]`); a separate `!Delay` has no effect, inside an action string it delays the rest of that string; at most
  10 000 bangs / 32 MB per call.
- **Why:** the manual's timing rule; the rest keeps real scripts working.
- **Skin impact:** reading a value right after setting it with a bang sees the old value, as on Windows.
- **Status:** identical

#### `SKIN:GetVariable()`, `SKIN:MakePathAbsolute()` and paths
- **Windows:** paths are Windows paths (`C:\…\Skin\`), and scripts split them with patterns such as
  `path:match('([^\\]-)%.([^%.]+)$')`.
- **Mac:** paths handed to scripts (MakePathAbsolute results, `@`, `CURRENTPATH`, `ROOTCONFIGPATH`, `SKINSPATH`,
  `SETTINGSPATH`, `PROGRAMPATH`, `ADDONSPATH`, `PLUGINSPATH`, and the same via `SKIN:ReplaceVariables`) use `\`
  separators (`\Users\me\Library\…\Skin\`); the nesting form `[#@]` and option values read with `GetOption` keep
  `/`. Every path a script gives back accepts `\` or `/`.
- **Why:** path-splitting patterns written for Windows then work unchanged (judgment call).
- **Skin impact:** paths a script displays use backslashes, as on Windows. Scripts written for Deskset should not
  assume `/`.
- **Status:** emulated

#### `SKIN:GetX / GetY / GetW / GetH`, `MoveWindow`, `FadeWindow`
- **Windows:** the skin window's position and size; MoveWindow moves it; FadeWindow fades at FadeDuration speed.
- **Mac:** positions in points from the top-left of the primary screen (as `!Move`); MoveWindow runs `!Move`;
  FadeWindow sets the window to `from` and animates it to `to` (0…255) over FadeDuration, in order with the script's
  bangs. The faded value is **not** saved: it lasts until the skin is refreshed or its AlphaValue is set again
  (`!SetTransparency`, the Transparency menu, the Manage window); OnHover and `!Hide` / `!Show` work on top of it.
- **Why:** macOS points and flipped y axis; the manual does not say whether the faded value persists, and keeping it
  transient never changes the user's saved setting.
- **Skin impact:** after a refresh the skin starts from its saved AlphaValue again.
- **Status:** emulated

#### `SKIN:ReplaceVariables()`, `SKIN:ParseFormula()` and Rainmeter 5.0 `SKIN` methods
- **Windows:** ReplaceVariables also replaces section variables; ParseFormula needs a parenthesized formula, returns
  nil otherwise; Rainmeter 5.0 adds `SKIN:SetOption(Section, Option, Value)`, `SKIN:SetOptionGroup(Group, Option, Value)`,
  `SKIN:SetVariable(Name, Value)`, `SKIN:ReadTextFile(Path)` and `SKIN:WriteTextFile(Path, Content[, Encoding])`.
- **Mac:** the same; ParseFormula also replaces variables first and accepts measure names; invalid input gives nil.
  `SKIN:ReadTextFile` decodes UTF-8 / UTF-16 / ANSI text files and `SKIN:WriteTextFile` writes UTF-8 (default),
  `UTF-8-BOM`, `UTF-16` (UTF-16 LE with BOM), `UTF-16BE`, or `ANSI` text files. When a Lua script fails to load, its
  Lua state is released immediately.
- **Why:** leniency and 5.0 manual.
- **Skin impact:** none.
- **Status:** identical

#### Rainmeter 5.0 Unicode string functions (`string.uc*`)
- **Windows:** Rainmeter 5.0 adds character-based (codepoint) `string.ucfind`, `ucmatch`, `ucgmatch`, `ucgsub`, `uclen`,
  `ucsub`, `uclower`, `ucupper`, `ucreverse`, `ucbyte` and `ucchar`; scripts saved with a UTF-8 BOM are read as Unicode.
- **Mac:** all supported (`string.uc*` enforces UTF-8 locale/Unicode semantics), both as `string.ucfind(s, …)` and as `s:ucfind(…)`.
- **Why:** as documented in the Rainmeter 5.0 manual (`SetW`/`SetH` also update dimensions immediately).
- **Skin impact:** none.
- **Status:** identical

#### Measure objects (`SKIN:GetMeasure`, `SELF`)
- **Windows:** GetValue, GetStringValue, GetRelativeValue, GetValueRange, GetMinValue, GetMaxValue, GetOption,
  GetNumberOption, GetName, Disable, Enable, and `SetOption(Option, Value)` (5.0).
- **Mac:** all of them; GetStringValue is after Substitute; GetOption sees `!SetOption` values; Disable / Enable and
  `SetOption` act at once; calling a method with `.` instead of `:` gives a clear error.
- **Why:** manual (judgment on the nil default).
- **Skin impact:** none.
- **Status:** identical

#### Meter objects (`SKIN:GetMeter`)
- **Windows:** GetOption, GetName, GetX(Absolute), GetY(Absolute), GetW, GetH, SetX…SetH, Hide, Show, and
  `SetOption(Option, Value)` (5.0).
- **Mac:** all of them. GetX() / GetY() return the position relative to the meter's container (the skin for
  ordinary meters), GetX(true) the position in the skin; GetW / GetH include Padding and are 0 for hidden meters;
  SetX…SetH and `SetOption` take effect at once. Before the end of the first update (main chunk, Initialize, first Update) the first
  Get / Set call lays the meters out provisionally from their options (see
  [Meter geometry before the first update](#meter-geometry-before-the-first-update)).
- **Why:** the manual does not define the non-absolute position of `r` / `R` meters (judgment call).
- **Skin impact:** scripts that expect GetX() to return an `r` offset get the position; a String meter bound to a
  measure has its real width only after the first update (read it again in a later Update()).
- **Status:** emulated

#### `print()`
- **Windows:** writes to the log.
- **Mac:** writes to the skin log at Notice level; at most 100 lines per second per script; lines over 2000
  characters are cut.
- **Why:** a print in a fast Update must not flood the log.
- **Skin impact:** none.
- **Status:** identical

#### `!CommandMeasure` and inline Lua
- **Windows:** `!CommandMeasure` runs Lua code in a script instance; `[&Script:Function(args)]` calls a function
  (DynamicVariables=1 needed in options; bangs always resolve it).
- **Mac:** the same; commands work on disabled and paused Script measures. In an option without DynamicVariables,
  `[&Script:…]` is resolved once, at the first update, like every section variable. Inline Lua: nil gives "" (logged); a
  table / function result, a missing function or an error leaves the text unresolved (logged); more argument forms
  are accepted (apostrophes inside strings, Windows paths with backslashes, Lua expressions).
- **Why:** manual; leniencies are judgment calls.
- **Skin impact:** none expected.
- **Status:** identical

#### `io` paths and text mode
- **Windows:** Windows paths, relative to the working folder; text mode turns "\r\n" into "\n".
- **Mac:** `\` or `/`; relative paths are relative to the skin folder; existing files are found case-insensitively;
  reading in text mode converts "\r\n" to "\n"; standard input reads nothing.
- **Why:** macOS has no text mode; the app's working folder is `/`.
- **Skin impact:** CRLF data files and Windows paths work. Reading Desktop, Documents or Downloads can show a macOS
  privacy prompt; if refused, `io.open` returns nil and an error.
- **Status:** emulated

#### `dofile` / `loadfile`
- **Windows:** "You must specify a full path".
- **Mac:** files are decoded like script files; relative paths are relative to the skin folder; without a file name
  they raise an error / return nil instead of reading standard input.
- **Why:** consistency with ScriptFile.
- **Skin impact:** none.
- **Status:** identical

#### `os.execute`
- **Windows:** runs a command through cmd.exe; skins mostly use `os.execute('start "" "https://…"')`.
- **Mac:** no shell command is run. `start …`, `cmd /c start …`, `open target` and a bare URL or existing file open
  the target (returns 0). Anything else returns 1 and is logged once.
- **Why:** Windows commands mean nothing to `/bin/sh`, and a blocking command would freeze the skin.
- **Skin impact:** commands that only open things work; others silently do nothing. Use RunCommand for real
  command lines.
- **Status:** partial

#### `os.getenv`
- **Windows:** Windows environment variables.
- **Mac:** real variables first; then USERNAME → USER, USERPROFILE / HOMEPATH → HOME, HOMEDRIVE → "", APPDATA /
  LOCALAPPDATA → `~/Library/Application Support`, TEMP / TMP → the temporary folder, PROGRAMFILES → `/Applications`;
  other names are nil.
- **Why:** scripts build paths from them.
- **Skin impact:** those paths point at the Mac equivalents.
- **Status:** emulated

#### `os.date`, `os.clock` and other `os` functions
- **Windows:** Microsoft C library (`%#d` removes leading zeros; `clock()` is wall-clock time).
- **Mac:** `%#x` flags are emulated; `os.clock` returns wall-clock seconds (the Mac C library would return CPU time);
  `math.random` sequences differ; `os.tmpname` makes `/tmp/lua_XXXXXX` with a name from the skin's random numbers.
- **Why:** scripts time animations with `os.clock`.
- **Skin impact:** none expected.
- **Status:** emulated

#### Error messages
- **Windows:** logged in the About window.
- **Mac:** logged as `[Measure] Script: Root/Sub/File.lua:12: message`; each distinct message once per script (at
  most 100), cut at 2000 characters.
- **Why:** log volume.
- **Skin impact:** repeated errors appear once.
- **Status:** emulated

#### Runaway scripts and memory
- **Windows:** not documented (an endless loop freezes Rainmeter).
- **Mac:** each outermost call may run 200 million instructions and 2 seconds; a stopped call raises "script stopped
  after … (endless loop?)" that `pcall` cannot catch; after 3 stops in a row the script is stopped until refresh
  (compatibility note). 64 MB per script, 512 MB for all scripts; 32 nested calls.
- **Why:** a skin must never hang or crash the app.
- **Skin impact:** legitimate scripts are far below the limits.
- **Status:** emulated

#### Threading
- **Windows:** scripts run on the skin's thread.
- **Mac:** scripts run synchronously on the thread that updates the skin (the main thread).
- **Why:** skins are not thread-safe.
- **Skin impact:** slow `io` on network volumes blocks the skin, as on Windows.
- **Status:** identical

---

## 9. Bundled plugins (core)

Rainmeter's plugins that need no Apple UI or media framework: ActionTimer, CoreTemp, SpeedFan, AdvancedCPU,
UsageMonitor, PerfMon, Ping, RunCommand, Quote, FolderInfo, FileView, RecycleManager, ResMon, WindowMessage and
VirtualDesktops, the third-party Mouse plugin (§9.8) with Slider, its version 2 (§9.9), the third-party MSI
Afterburner plugin and Deskset's own MacSensors (§9.3). Details: [`compat/plugins.md`](compat/plugins.md).

### 9.1 General

#### Plugin names and aliases
- **Windows:** `Measure=Plugin` + `Plugin=Name`, `Name.dll` or `Plugins\Name.dll`; RecycleManager also as a measure.
- **Mac:** every form is accepted, case-insensitively, including `PingPlugin` / `Ping`, `QuotePlugin` / `Quote`,
  `PerfMon` / `PerfMonPlugin`, `SpeedFanPlugin` / `SpeedFan`, `WindowMessagePlugin` / `WindowMessage`,
  `MSIAfterburner`, `MacSensors`.
- **Why:** legacy skins use every spelling.
- **Skin impact:** none.
- **Status:** identical

#### Range (MinValue / MaxValue) of plugin measures
- **Windows:** measures that cannot know their maximum use the smallest and largest values seen; CoreTemp and
  SpeedFan say MinValue / MaxValue "must be added" for percentages.
- **Mac:** every core plugin measure whose number changes (CoreTemp, SpeedFan, MSIAfterburner, AdvancedCPU,
  UsageMonitor, PerfMon, ResMon, Ping, RunCommand, FolderInfo, FileView, RecycleManager) tracks its observed range
  unless MinValue / MaxValue are set; ActionTimer, Quote, WindowMessage, VirtualDesktops, Mouse and Slider keep the
  fixed 0…1 range; MacSensors has a range per kind of sensor (§9.3).
- **Why:** the manual describes this for plugin measures in general.
- **Skin impact:** bars without MaxValue scale to the largest value seen, as on Windows.
- **Status:** identical

#### Background work and unloading
- **Windows:** plugins work in their own threads; RunCommand kills hidden programs on refresh / unload.
- **Mac:** pings, commands, folder scans, the Trash and per-process sampling run in the background and hand their
  results to the skin (the value is set before the plugin's FinishAction runs). On refresh / unload timers stop,
  pings are cancelled and hidden RunCommand programs are killed.
- **Why:** nothing may block the skins.
- **Skin impact:** a background value appears at the next update or when FinishAction runs.
- **Status:** emulated

#### Windows paths in plugin options
- **Windows:** Path / PathName / Folder / StartInFolder / OutputFile / IconPath take Windows paths.
- **Mac:** `\` becomes `/`; `%USERPROFILE%`, `%HOMEDRIVE%%HOMEPATH%` → home folder; `%APPDATA%` / `%LOCALAPPDATA%` →
  `~/Library/Application Support`; `%TEMP%` → the temporary folder; `%PUBLIC%` → `/Users/Shared`;
  `%PROGRAMFILES%` → `/Applications`; `%PROGRAMDATA%` → `/Library/Application Support`; `%WINDIR%` → `/System` (the full mapping is under Variables;
  unbracketed `%Name%` is not expanded in skins with `SyntaxVersion=2`); `C:\Users\<anyone>\X` → `~/X` (Videos → Movies, My Pictures → Pictures, …); other drive-letter paths → the same path
  under `/`; relative paths from the skin folder.
- **Why:** the Mac has no drives and a different home layout (judgment call).
- **Skin impact:** galleries of `%USERPROFILE%\Pictures`, notes in Documents etc. work; paths to other drives usually
  do not exist.
- **Status:** emulated

#### Privacy prompts
- **Windows:** no prompts.
- **Mac:** reading Desktop, Documents, Downloads, removable or network volumes (Quote, FolderInfo, FileView) asks once;
  controlling Finder (RecycleManager emptying, FileView Properties) asks once for Automation; RecycleManager `Size`
  needs Full Disk Access (no prompt; without it a compatibility note says so). Refused → empty values / nothing
  happens, logged once.
- **Why:** macOS privacy protection.
- **Skin impact:** a one-time system dialog ([§4](#4-macos-permissions)).
- **Status:** emulated

### 9.2 ActionTimer

#### ActionList, Wait, Repeat, Execute, Stop
- **Windows:** `ActionListN=Action | Wait ms | Repeat Action, ms, count`; Execute starts a list, Stop ends it; a running
  list ignores Execute.
- **Mac:** identical semantics; lists run in parallel; a list counts as finished when its last action starts, so that
  action can `Execute` the same list again (the usual way to loop an animation).
- **Why:** —
- **Skin impact:** none.
- **Status:** identical

#### Timing
- **Windows:** "as fast as it possibly can", paced by the Waits.
- **Mac:** steps run on the main run loop (also while a menu is open); each Wait is counted from the previous step's
  scheduled time (no drift); a step more than 100 ms late restarts the schedule instead of firing missed steps in a
  burst; at most 64 actions per run-loop turn; counts capped at 10 million, waits at 24 h.
- **Why:** drawing must happen on the main thread; drift-free scheduling.
- **Skin impact:** animations are at least as smooth.
- **Status:** emulated

#### Variables in actions and other details
- **Windows:** actions work like any action option; `!UpdateMeasure` is needed to pick up changed `#Variables#`.
- **Mac:** the same; `[SectionVariables]` are resolved when each action runs; commands work while the measure is
  disabled or paused; an undefined list is logged; the value is 0.
- **Why:** judgment where the manual is silent.
- **Skin impact:** none.
- **Status:** identical

### 9.3 Hardware sensors: CoreTemp, SpeedFan, MSI Afterburner, MacSensors

Windows skins get temperatures, fan speeds, clocks and power from other programs (Core Temp, SpeedFan, MSI
Afterburner, HWiNFO). Deskset reads the Mac directly, for these plugins, for the thermal zone and GPU counters of
UsageMonitor / PerfMon, and for its own MacSensors plugin. Verified on an M4 Pro MacBook Pro; the M1–M3 rules and
Intel Macs are untested.

#### Where the values come from
- **Windows:** the plugins read the programs' shared memory.
- **Mac:** one sensor service reads, without privileges and strictly read-only: the System Management Controller
  (temperatures, fans, whole-Mac power; only three read commands can be sent, nothing is ever written, so no fan or
  setting can change), IOReport on Apple silicon (CPU / GPU / Neural Engine / memory power, both dies added up on
  Ultra chips; per-core and GPU clocks), the HID temperature sensors (when the SMC has no CPU temperatures), the
  GPU's statistics (usage, memory in use) and the battery's registry entry (health, cycles, voltage, current). Only
  the groups of sensors some skin asks for are read, in the background, at most about once a second; so the first
  update after a skin loads shows 0 and the next one the reading, and a measure that updates less often shows the
  value read at its previous update. A virtual machine or a future macOS without one of these sources simply lacks those sensors.
- **Why:** macOS has no public API for any of this.
- **Skin impact:** `Deskset --system-report` lists every sensor of this Mac with its reading and source.
- **Status:** emulated

#### Approximations
- **Windows:** per-core values come from the CPU's registers.
- **Mac:** Apple documents no sensor names: keys are grouped by name per chip family, and each value is the hottest
  valid key of its group. On Apple silicon no key names one core, so `cpu.core.N` (CoreTemp `Temperature`) is the
  hottest sensor of the core's cluster (the whole CPU on M1 / M2); Intel Macs number their core keys from 1 or 0,
  and core N is the N-th such key. Readings a powered-down cluster reports (below
  10 °C, or exactly 40.0 °C) are ignored; while every sensor of a CPU cluster or the GPU is powered down, it reports
  the chip's temperature. Clocks are averages over the last interval while running (a core that did not run shows
  its lowest clock); the CPU voltage is the voltage the running cores asked for. TjMax is nominal: 110 °C on Apple
  silicon (112 °C was seen under full load), 100 °C on Intel Macs; there is no TDP.
- **Why:** judgment calls, following how the readings behave at idle and under load.
- **Skin impact:** values follow the load and can differ by a few degrees from other monitoring apps; per-core
  temperature bars of one cluster move together.
- **Status:** emulated

#### CoreTemp
- **Windows:** reads the Core Temp application, which must be running.
- **Mac:** `Load` = per-core CPU usage (0-based index); `CpuName` = the processor name ("Apple M4 Pro");
  `MaxTemperature` (default) = the hottest CPU sensor; `Temperature` = the core's (its cluster's) temperature;
  `TjMax` nominal; `Power`, `Vid`, `CpuSpeed`, `CoreSpeed` from IOReport on Apple silicon (Intel: the rated clock,
  no power or voltage); `Tdp` 0; bus speed 100 MHz and multipliers = clock ÷ 100 when the clock is measured. Always
  Celsius. A value this Mac does not report is 0 (logged once).
- **Why:** no Core Temp on the Mac; Apple silicon has no front-side bus and no published TDP.
- **Skin impact:** temperatures, clocks and power work; "distance to TjMax" can go slightly negative under full load.
- **Status:** emulated

#### SpeedFan
- **Windows:** reads the SpeedFan application (temperatures, fans, voltages), numbered by the PC's chips.
- **Mac:** the same options in a fixed order on every Mac: temperatures 0 CPU, 1 GPU, 2 chip, 3 battery, 4 SSD,
  5 performance cores, 6 efficiency cores, then core 1, 2…; fans 0, 1… (RPM); voltages 0 CPU, 1 battery. A sensor
  this Mac lacks reads 0 in its place; F / K conversion as documented.
- **Why:** no SpeedFan on the Mac (judgment: a fixed order).
- **Skin impact:** a skin set up for a PC's numbering may show another sensor at a number; set `SpeedFanNumber`.
- **Status:** emulated

#### MSI Afterburner (third-party)
- **Windows:** reads MSI Afterburner's monitoring; `DataSource=` the name Afterburner shows (seen in public skins:
  `GPU temperature`, `Fan speed`, `Core clock`, `Memory clock`, `Memory usage`; the other names below are monitoring
  names Afterburner lists in its settings, as public guides show them).
- **Mac:** `GPU temperature`, `GPU usage`, `Core clock` (MHz) and `Memory usage` (MB; on Apple silicon the unified
  memory the GPU has in use) from the sensors; `Memory clock` 0 on Apple silicon (the GPU has no memory of its own);
  `Fan speed` = a discrete GPU's own fan, else the fastest Mac fan as a percentage of its maximum; `Fan tachometer`
  (RPM), `GPU power` / `CPU power` (W), `CPU temperature` / `CPUn temperature`, `CPU usage`, `CPU clock`, `RAM usage`
  (MB) too; `GPU1 …` = `GPU …`; any other name (`GPU2 …`, `Power` as a percentage of the card's limit, `Framerate`)
  reads 0, logged once.
- **Why:** no Afterburner on the Mac; Apple silicon's GPU shares the Mac's memory and fans.
- **Skin impact:** GPU panels show temperature, clock, fan and memory; the VRAM clock reads 0 on Apple silicon.
- **Status:** emulated

#### MacSensors (Deskset)
- **Windows:** no such plugin.
- **Mac:** `Plugin=MacSensors` with `Sensor=` a catalog key: temperatures `cpu`, `cpu.performance`, `cpu.efficiency`,
  `cpu.core.N`, `gpu`, `soc`, `battery`, `ssd`; fans `fan.N` (+ `.min`, `.max`, `.target`); power `power.system`,
  `power.adapter`, `power.cpu`, `power.gpu`, `power.ane`, `power.dram`; clocks `frequency.cpu`,
  `frequency.cpu.performance`, `frequency.cpu.efficiency`, `frequency.cpu.N`, `frequency.gpu`; `voltage.cpu`;
  `gpu.usage`, `gpu.memory`; `battery.health`, `battery.cycles`, `battery.voltage`, `battery.current` (numbered keys
  count from 1). `Scale=C` / `F` / `K` for temperatures. The number is the reading, the string the reading with its
  unit ("52 °C", "2317 RPM"), empty while there is none. Default ranges: 0–100 °C and 0–100 %, a fan's own minimum
  and maximum, a cluster's lowest and highest clock; other kinds follow the values seen. `!CommandMeasure <measure>
  List` logs every sensor this Mac has. `Sensor=thermal` is macOS's thermal state: 0–3, "Nominal", "Fair", "Serious"
  or "Critical". A sensor this Mac lacks reads 0 and is logged once; with `MacOptional=1` (a second fan, a battery)
  it is not logged.
- **Why:** Deskset's own plugin for new skins; the Skin Studio offers it as "Temperature" live data.
- **Skin impact:** not available in Rainmeter; a skin using it is Mac-only.
- **Status:** Mac-only

### 9.4 Process and performance counters

#### AdvancedCPU (deprecated)
- **Windows:** process CPU time scaled by the number of cores; `TopProcess`, `CPUInclude` / `CPUExclude`.
- **Mac:** CPU time used since the previous update, in 100 ns units (as Windows' counters), so skins' own
  percentage maths works; `Idle` = idle time of all cores; processes of other users (WindowServer, kernel_task,
  daemons) are reported together as one process named `System`; names are Mac executable names; `.exe` is ignored in
  lists; `Rainmeter` means Deskset; sampled once a second in the background.
- **Why:** macOS hides other users' process details; no blocking work on the main thread.
- **Skin impact:** "System" can appear as a top process (exclude it with `CPUExclude=Idle;System`); lists naming
  Windows programs match nothing; values appear after the first two samples.
- **Status:** emulated

#### UsageMonitor
- **Windows:** any Performance Monitor Category / Counter / Instance, or an Alias (CPU, RAM, IO, GPU, VRAM…).
- **Mac:** the common counters are emulated: Process (`% Processor Time`, `Working Set - Private`, `Private Bytes`,
  `Virtual Bytes`, `Thread Count`, `ID Process`, IO bytes/sec…), Processor (per-core times, and
  `Processor Frequency`: the fastest cluster's clock for every core, as CoreTemp's `CpuSpeed`), Memory (`Available
  Bytes`, `Committed Bytes`, `Commit Limit`…), Paging File, Network Interface (bytes/sec), LogicalDisk / PhysicalDisk
  (free space, bytes/sec), System (processes, threads, uptime, load). Index, Name, Blacklist / Whitelist, Rollup,
  Percent, RawValue and PIDToName follow the manual (names also match case-insensitively and without `.exe`).
  Initial sampling runs before `UpdateDivider` skips later cycles so first-load readings populate promptly.
  Thermal Zone Information (`\_TZ.CPU`, the hottest CPU sensor, in K) and GPU Engine (Alias=GPU: one instance "GPU",
  the whole GPU's usage) read the hardware sensors (§9.3); per-process GPU memory and anything else read 0, the rest
  listed as a compatibility note.
- **Why:** macOS has no Performance Monitor; these are the Darwin equivalents.
- **Skin impact:** top-process lists, per-core loads, network, memory, CPU temperature and GPU usage counters work;
  per-process GPU and exotic counters read 0.
- **Status:** partial

#### PerfMon (deprecated)
- **Windows:** `PerfMonObject` / `Counter` / `Instance`, with or without `PerfMonDifference`.
- **Mac:** the same counters as UsageMonitor, reported as raw values (with PerfMonDifference=1 the change since the
  previous update; Processor `% Processor Time` is an inverse timer, as skins expect). An unknown network adapter
  name means all interfaces.
- **Why:** judgment from the manual's description.
- **Skin impact:** per-core graphs (PogPack) work; unknown counters (e.g. `Current Bandwidth`) read 0.
- **Status:** partial

#### ResMon
- **Windows:** GDI, USER, Handle and Window counts, optionally for one process.
- **Mac:** `Handle` = open file descriptors (of the named processes, else the whole system); GDI, USER and Window read 0.
- **Why:** macOS has no GDI / USER objects.
- **Skin impact:** GDI / USER displays read 0.
- **Status:** partial

### 9.5 Ping and RunCommand

#### Ping
- **Windows:** round-trip time to `DestAddress`; `UpdateRate`, `Timeout`, `TimeoutValue`, `FinishAction`.
- **Mac:** an unprivileged ICMP echo on a background thread (IPv4 preferred); pings on the first update and every
  UpdateRate updates; whole milliseconds; 0 until the first reply. Unresolvable names and send errors count as a
  timeout; an empty DestAddress pings nothing.
- **Why:** macOS allows ICMP echo without root.
- **Skin impact:** none; offline skins show TimeoutValue.
- **Status:** identical

#### RunCommand: how commands run
- **Windows:** `Program` (default cmd.exe) + `Parameter`, run hidden, standard output captured.
- **Mac:** the command line runs through `/bin/sh -c` in the skin folder with a PATH that includes Homebrew and a
  UTF-8 locale. An empty Program or `cmd.exe` means "the Parameter is the command line"; a Mac program (`python3`,
  `osascript`) gets the Parameter appended. Quotes, escapes and redirections reach the shell unchanged.
- **Why:** POSIX commands are the Mac's command-line programs.
- **Skin impact:** portable commands (`curl …`, `echo`, `whoami`, `hostname`) work unchanged.
- **Status:** emulated

#### RunCommand: Windows-only commands
- **Windows:** any Windows program or cmd.exe command.
- **Mac:** never passed to the shell: PowerShell, wscript / cscript, mshta, rundll32, cmd built-ins without a Mac
  counterpart (`dir`, `copy`, `del`, `tasklist`, `wmic`, `reg`, `netsh`…), programs ending in `.exe`, `.bat`, `.cmd`,
  `.ps1`, `.vbs`…, command lines with cmd.exe variables, drive-letter or UNC paths. They fail with error 103 before
  anything starts. Shared names (`find`, `sort`, `date`, `ping`, `for`…) run through the shell unless they use Windows
  syntax (`/switches`). Translated: `start` / `explorer target` → `open target`; Windows `ping -n N` → `ping -c N`;
  `type file` → `cat file`; cmd's `&` separator → `;`; `2>nul` → `/dev/null`.
- **Why:** running a Windows command line in another shell could do something the author did not mean.
- **Skin impact:** PowerShell / WMIC-based info skins show nothing (error 103); portable and Mac command lines work.
- **Status:** partial

#### RunCommand: FinishAction after a failed start
- **Windows:** FinishAction runs when the program has finished; 103 is "Cannot start program".
- **Mac:** after error 103 the FinishAction still runs, so skins that wait for it move on (except when the same
  measure failed less than a second earlier, to avoid loops). Judgment call.
- **Why:** graceful degradation for Windows-only commands.
- **Skin impact:** an empty result instead of waiting forever.
- **Status:** emulated

#### RunCommand: values, error codes, State, Close, Kill, Timeout, output
- **Windows:** -1 before the first run, 0 running, 1 success, 100–106 errors; `State` Hide / Show / Minimized /
  Maximized; Close continues gathering output if the program refuses to close; only Timeout may run FinishAction
  before actual exit ([manual](https://docs-v5.rainmeter.net/manual/measures/runcommand/)). OutputType UTF16 / UTF8 / ANSI.
- **Mac:** the same codes; the exit status does not matter; standard error is discarded (`2>&1` keeps it); output
  capped at 16 MB. Command-line programs have no window, so `State` only decides whether a program is killed on
  refresh / unload (Hide, the default). Close = SIGTERM, Kill = SIGKILL, to the process group. Close keeps collecting
  output until exit, without blocking the skin; Run returns 101 meanwhile, and OutputFile / FinishAction wait for
  final output. A configured Timeout still finishes with the output so far, even if its SIGTERM request is ignored
  (SIGKILL with State=Hide). Output is read as UTF-8 whatever OutputType says; OutputFile uses its specified encoding.
- **Why:** no Windows close-message equivalent for Mac command-line programs; Mac programs write UTF-8.
- **Skin impact:** Close no longer cuts off output after one second. Use Kill or a positive Timeout for a bounded run.
- **Status:** emulated

### 9.6 Files and folders

#### QuotePlugin
- **Windows:** a random part of a file (split by `Separator`) or a random file of a folder (`Subfolders`,
  `FileFilter`).
- **Mac:** the same; a new random item at every update, never the same twice in a row; hidden and Finder files are
  skipped; files decoded like skin files; the folder is read in the background (again when older than a minute); at
  most 100 000 items.
- **Why:** no file I/O on the main thread.
- **Skin impact:** the value is empty for a moment after loading.
- **Status:** identical

#### FolderInfo
- **Windows:** FileCount / FolderCount / FolderSize with RegExpFilter, subfolders, hidden and system files.
- **Mac:** the same options; hidden = dot files and the hidden flag; system = Finder bookkeeping files
  (`.DS_Store`, `._*`…); packages (`.app`) are folders; links are not followed; scans run in the background (a slow
  scan is repeated less often); at most 2 million entries.
- **Why:** Mac file attributes; no I/O on the main thread.
- **Skin impact:** counts can differ slightly from Explorer's; large folders never freeze the skin.
- **Status:** emulated

#### FileView
- **Windows:** a parent measure lists a folder (default "This PC"); children read items by Index; commands
  FollowPath, Open, PreviousFolder, ContextMenu, Properties; `Type=Icon` delivers icons in memory when `IconPath` is omitted, or writes to `IconPath` when set.
- **Mac:** the same model; the default path is `/Volumes/` (the mounted volumes); Finder-like order (`..`, folders,
  files; natural name sort); FileDate in the user's locale; paths use `/`. `Type=Icon` renders Finder's icon at IconSize
  in the background: kept in memory (`fileview-icon:` virtual path) when `IconPath` is omitted so the skin directory is not written to, or written as a real `.ico` file for `.ico` `IconPath` targets up to 256 px and as PNG data otherwise (the Image meter
  reads all of them), creating missing folders on `IconPath`. A symbolic link or Finder alias gets the icon of the item it
  leads to, without Finder's arrow (one that cannot be followed keeps its own icon). ContextMenu reveals the item in
  Finder (another app's Finder context menu cannot be shown); Properties opens Finder's Get Info window (Automation
  permission).
- **Why:** macOS paths and APIs; the manual does not say how links are drawn, and on macOS 26 `/Applications/Safari.app`
  is a link.
- **Skin impact:** right-click menus become "show in Finder"; skins that parse `\` out of paths need `/`. A link or
  alias to an item in Desktop, Documents or Downloads may make macOS ask for access to that folder once.
- **Status:** partial

#### RecycleManager
- **Windows:** `Count` / `Size` of the Recycle Bin; OpenBin, EmptyBin, EmptyBinSilent (`!CommandMeasure`, and since
  Rainmeter 5.0 `!RecycleManager:OpenBin` / `:EmptyBin` / `:EmptyBinSilent`).
- **Mac:** the Trash (`~/.Trash` plus the Trash of other internal volumes). Count works without permission; Size
  needs Full Disk Access (else 0, with a compatibility note and a log line saying where to grant it; the note goes
  away once the size can be read). OpenBin opens the Trash in Finder; EmptyBin asks through Finder's own confirmation,
  EmptyBinSilent empties without it (Automation permission for Finder). The `Drives=` option of old skins is ignored:
  every volume's Trash counts.
- **Why:** macOS protects the Trash's contents; the Trash belongs to Finder and is not split by drive letter.
- **Skin impact:** item counts work; size skins show 0 until Full Disk Access is granted.
- **Status:** partial

### 9.7 No macOS counterpart

#### WindowMessage
- **Windows:** sends window messages to another program's window and returns the result or its title.
- **Mac:** value 0, string "", commands ignored (logged once).
- **Why:** macOS has no window messages; other apps' window titles need Screen Recording permission.
- **Skin impact:** Winamp-style controls do nothing.
- **Status:** not supported

#### VirtualDesktops
- **Windows:** a plugin for the Dexpot / VirtuaWin desktop managers.
- **Mac:** a single desktop is reported (count 1, current 1, name "Desktop 1"); commands are ignored.
- **Why:** macOS Spaces have no public API.
- **Skin impact:** desktop pagers show one desktop.
- **Status:** not supported

### 9.8 Mouse (third-party: drag sliders)

#### Actions, `$MouseX$` / `$MouseY$`, RelativeToSkin
- **Windows:** the plugin runs every mouse action option "not limited to a meter", plus `MouseMoveAction` and
  `LeftMouseDragAction` … `X2MouseDragAction` (after the move action); `$MouseX$` / `$MouseY$` are relative to the skin,
  or with `RelativeToSkin=0` to "the monitor's top-left corner".
- **Mac:** the same actions: Down / Up / DoubleClick of all five buttons, the scroll actions, MouseMoveAction (also as
  `MoveAction`), the drag actions, and MouseOverAction / MouseLeaveAction when the pointer comes over / leaves the skin.
  A double click runs the DoubleClick action when set, falling back to the corresponding Down action when DoubleClick is empty. RelativeToSkin=0 gives screen coordinates from the
  primary screen's top-left corner; `$MouseX:%$` / `$MouseY:%$` are not replaced. The value is 0.
- **Why:** judgment for the hover actions ("all action options") and for "the monitor".
- **Skin impact:** none expected.
- **Status:** identical

#### Where the input comes from, and the order
- **Windows:** version 3.2 watches the mouse input of Rainmeter's own windows (earlier versions hooked the mouse
  globally); forum posts report that without RequireDragging a drag stops reaching it once the pointer leaves the skin.
  The order against the skin's own mouse actions is not documented.
- **Mac:** the skin window's input. A press that started on the skin is followed until its button goes up, also outside
  the skin; a press that started elsewhere is never a drag; ⌘-presses and Control-clicks are not reported; a lost
  release is reported with the next move. The Mouse measures get each event before the meters.
- **Why:** macOS hands a press's drags and release to the window where it started; a lost release would leave a skin
  half-way through a drag.
- **Skin impact:** sliders keep following the pointer past the skin's border. When a meter's LeftMouseDownAction enables
  or starts the measure, the measure's own LeftMouseDownAction does not run for that press.
- **Status:** emulated

#### RequireDragging, Start and Stop; disabled and paused
- **Windows:** with `RequireDragging=1` the plugin accepts `!CommandMeasure … "Start"` / `"Stop"` "to set mouse
  capturing to happen outside borders"; without it a paused or disabled measure needs DynamicVariables=1 and an update.
- **Mac:** with RequireDragging=1 the actions run only between Start and Stop (the commands also work while the measure
  is disabled or paused); without it Start / Stop are ignored with a warning. Disabling or pausing stops the actions at
  once; enabling works without an update (the documented update works too). `!Mouse:StartCapture` / `!Mouse:StopCapture`
  (and `StartCapture` / `StopCapture`) display a capture overlay using `CaptureOverlayColor` and
  `CaptureOverlayCursorName` (default `ARROW`) to capture pointer events across screens until stopped.
- **Why:** judgment — published skins start the measure from the meter being dragged and stop it on release, and skins
  with one measure per slider rely on only the started one reacting.
- **Skin impact:** none expected.
- **Status:** emulated

#### Delay / UpdateRate and options of older versions
- **Windows:** Rainmeter 5.0 `Measure=Mouse` documents `Delay` (default 16 ms; legacy version 3.0 `UpdateRate`) as the interval in milliseconds for executing move and drag actions. Older versions also had `NeedsFocus`; versions 2.x were a plugin named
  Slider.
- **Mac:** move and drag actions run at most once per `Delay` (or legacy `UpdateRate`, default 16) milliseconds (0 = every move); the newest waiting
  position runs when the interval ends or before the measure's next other action, so a release comes after the final
  drag position. Invalid `CaptureOverlayCursorName` values log an error and fall back to `ARROW`. NeedsFocus is ignored. `Plugin=Slider` is a measure of its own (§9.9, keeping its 20 ms default).
- **Why:** the documented meaning; it also spares skins whose drag action writes a file on every move.
- **Skin impact:** at most ~62 move / drag actions a second by default (`Delay=16`). A measure with NeedsFocus=1 also acts while its
  skin does not have the focus.
- **Status:** partial

### 9.9 Slider (third-party: the Mouse plugin's version 2)

#### Options and actions
- **Windows:** `MouseButton` (Left, Right or Middle) picks the button; `ClickAction` / `ReleaseAction` run when it is
  pressed / released, `DragAction` when it is pressed and the mouse moves, `HoldAction` when it is held for
  `HoldDelay` milliseconds (default 300), and `MoveAction` when the mouse moves. `$MouseX$` / `$MouseY$` and
  `RelativeToSkin` work as in the Mouse plugin.
- **Mac:** the same. MouseButton is read in any case (any other value is the left button, with a warning);
  MoveAction also runs during a drag, before DragAction; a double click is one more press. Version 3's options and
  undocumented ones (`MoveDelay`) are not read, and there are no commands. The value is 0.
- **Why:** judgment for MoveAction during a drag and for other MouseButton values.
- **Skin impact:** none expected. With MouseButton=Right a right click still opens the skin menu, unless a meter's
  right-button action keeps it closed.
- **Status:** identical

#### Which input it gets
- **Windows:** not documented as such; version 2 watches the mouse on its own thread, and version 3.2 "Uses process
  hook instead of a global one", so version 2 sees the mouse on the whole screen. Published skins expect clicks
  anywhere (Keystrokes' mouse buttons; VisBubble's settings window closes its pop-up menus on them).
- **Mac:** on the skin, the Mouse plugin's input (§9.8): presses of the tracked button, followed until the button goes
  up, also outside the skin, and moves over the skin. Elsewhere on the screen — other apps, the desktop, transparent
  parts of skins, hidden or click-through skins, Deskset's other windows (another skin, the skin editor, the Manage
  window) — the same actions run: Click / Release for the tracked button, Drag and Hold for its presses there,
  MoveAction for every move and drag, with `$MouseX$` / `$MouseY$` outside the skin (screen coordinates with
  RelativeToSkin=0, on any screen). A skin's own window never reports a click twice; input from elsewhere reaches only
  Slider measures, in file order. A Control-click elsewhere is a left press.
- **Why:** judgment — the whole-screen watching of the versions before 3.2, which skins written for version 2 rely on.
- **Skin impact:** none expected: Keystrokes shows every click, VisBubble closes its pop-up menus on clicks elsewhere.
- **Status:** emulated

#### Watching the mouse elsewhere on the screen
- **Windows:** a hook or a polling thread; nothing is asked of the user.
- **Mac:** AppKit's event monitors (other apps; Deskset's own windows), mouse events only: no permission (only key
  events would need Accessibility; keys are never watched). They exist only while a loaded skin has an enabled, unpaused
  Slider measure whose actions need them, watch only that (the button's presses and releases, its drags for Drag / Hold
  while a press made elsewhere is held, every move for MoveAction), and go when no such measure remains (disabled,
  unloaded, refreshed without it, quit). Previews, `--render` and the self-tests never watch. Input reaches the skins on
  the main thread right after macOS reports it; move and drag actions keep their 20 ms cooldown. A press in Deskset's
  own windows is followed by reading the pointer every 20 ms until its button goes up (their controls take its drags and
  release).
- **Why:** macOS has no global mouse hook without Accessibility; event monitors need none.
- **Skin impact:** clicks in Deskset's own menus are not seen, and moves over Deskset's windows other than skins may be
  missed. With a MoveAction, the action runs whenever the mouse moves anywhere (at most 50 times a second).
- **Status:** emulated

#### HoldAction, the 20 ms cooldown, disabled and paused
- **Windows:** HoldAction runs when the button "is held for a delay"; version 2.0.0.24 runs "with a 20 ms cooldown".
  Nothing else is documented.
- **Mac:** the hold runs once per press, when the button is still down after HoldDelay, with the pointer's position
  then; a release before that ends it. Move and drag actions run at most every 20 ms, and a waiting position runs
  before a release or a hold. Disabled and paused as for the Mouse plugin: a measure turned on by the pressed meter
  (NXT-OS's scroll bars) drags and releases that press, but its ClickAction does not run for it. A disabled or paused
  measure does not watch the mouse elsewhere: a press made elsewhere meanwhile is not followed once it is on again.
- **Why:** judgment — the documentation says nothing more.
- **Skin impact:** at most 50 move / drag actions a second; the last position is never lost.
- **Status:** emulated

---

## 10. Audio, media, network and UI plugins

These plugins are rebuilt on Core Audio, AppleScript (Music / Spotify), CoreWLAN and AppKit. Details:
[`compat/audio.md`](compat/audio.md) and [`compat/media-ui.md`](compat/media-ui.md); Deskset's own weather and sun
plugins (§10.8): [`compat/weather.md`](compat/weather.md). Permissions are summarised in [§4](#4-macos-permissions).

### 10.1 AudioLevel (visualizers and level meters)

#### The plugin
- **Windows:** monitors the post-mixer signal of a Windows audio endpoint with a WASAPI loopback capture.
- **Mac:** implemented natively (`AudioLevel`, `AudioLevel.dll`, `Plugins\AudioLevel.dll`). One shared capture
  engine serves every skin: a stream is captured once however many skins use it, starts at the first update of the
  first parent measure in a skin window — never when a skin is only checked (the Manage window, for skins that are not
  loaded) or drawn with `--render` — and stops 3 s after the last one is gone; capture also pauses while skin updates
  are paused (sleep, displays asleep, another user's session), and system audio is captured only while another app
  plays sound (below). Cost on Apple silicon: 0.1–0.3 % of one core for typical visualizers.
- **Why:** WASAPI does not exist on macOS.
- **Skin impact:** none for skin authors.
- **Status:** emulated

#### `Port=Output` (system audio), macOS 14.2 and later
- **Windows:** loopback capture of the default (or `ID`) output endpoint.
- **Mac:** a Core Audio process tap: without `ID` a stereo mixdown of everything apps play; with an `ID` naming an
  output device, that device's stream. Recreated when the output device, the device list or the sample rate changes
  (≈ 0.3 s gap). An output device that also has inputs (USB interfaces, headsets) is not added to the capture
  aggregate, so a visualizer never records a microphone or switches Bluetooth headphones to their call profile.
- **Why:** process taps are the public API for system audio capture.
- **Skin impact:** macOS asks once for **System Audio Recording** and shows its purple recording indicator while the
  tap runs. If refused, macOS delivers silence (levels 0); `MacPermission` 1 (below) is Deskset's suspicion of it.
- **Status:** emulated

#### System audio only while another app plays (macOS 14.2+)
- **Windows:** the loopback capture runs while the skin is loaded, and nothing shows it.
- **Mac:** a system-audio stream is tapped only while another process runs audio output (Core Audio's process
  objects, followed with listeners). When the last one stops, the tap stays 5 s more, then goes — and with it the
  purple recording indicator and the busy output device; the next sound starts it again at once. Meanwhile the levels
  read 0 and `DeviceStatus` reads 1. So the permission prompt comes the first time something plays while a
  visualizer is loaded. Not on macOS 13 – 14.1, nor for `Port=Input`.
- **Why:** a visualizer at rest should not look like it records, nor keep the output device awake.
- **Skin impact:** none; a system sound starts the tap for about 5 s.
- **Status:** emulated

#### `AudioLevel`: `OnAudioStartAction` and `OnAudioEndAction`
- **Windows:** Rainmeter 5.0 adds `OnAudioStartAction` and `OnAudioEndAction` on parent `AudioLevel` measures.
- **Mac:** implemented natively on parent measures when non-silent audio activity begins or returns to silence.
- **Why:** aligns idle/visualizer state actions with Rainmeter 5.0.
- **Skin impact:** visualizers can show or hide automatically when audio starts or stops.
- **Status:** emulated

#### `Port=Output` on macOS 13 – 14.1
- **Windows:** as above.
- **Mac:** ScreenCaptureKit audio capture of the whole system mix; needs the **Screen Recording** permission and a
  restart of Deskset after granting it; `ID` cannot select a device.
- **Why:** process taps do not exist before 14.2.
- **Skin impact:** a Screen Recording prompt for a visualizer is surprising; values are 0 until granted.
- **Status:** emulated (not tested on those macOS versions)

#### `Port=Input`
- **Windows:** capture of the default (or `ID`) input endpoint.
- **Mac:** the input device directly, following default-input changes; needs the **Microphone** permission.
- **Why:** —
- **Skin impact:** the orange microphone indicator while capturing; refused → 0, `DeviceStatus` 0, `MacPermission` 1
  and a compatibility note. Deskset tries again every 10 s, so the levels start (and the note goes away) once the microphone is allowed.
- **Status:** identical (different permission UI)

#### `ID`
- **Windows:** a Windows endpoint ID such as `{0.0.0.00000000}.{…}`.
- **Mac:** a Core Audio device UID or, for convenience, a device name (`ID=MacBook Pro Microphone`). An ID that matches
  nothing (every Windows ID) falls back to the default device (logged once).
- **Why:** Windows endpoint IDs mean nothing on a Mac.
- **Skin impact:** skins shipped with a Windows ID use the default device. `Type=DeviceList` shows the IDs to use.
- **Status:** emulated

#### Parent / child measures and judgment calls
- **Windows:** a parent captures; children (`Parent=`) read values; only Type, Channel, FFTIdx and BandIdx can change
  dynamically.
- **Mac:** the same (parent options are read once). Judgment calls: an invalid `Port` means Output; a parent's own
  value is 0 unless it has a `Type`; a child with a missing or wrong parent, an unknown Type or Channel reads 0 / Sum
  with one warning; a parent disabled at load starts no capture until enabled, and a parent disabled later with
  `!DisableMeasure` lets its capture go (the stream stops 3 s later unless another parent uses it, and its children
  read 0) until `!EnableMeasure`.
- **Why:** the manual is silent on these.
- **Skin impact:** none for valid skins.
- **Status:** identical

#### `Channel`
- **Windows:** L/FL/0, R/FR/1, C/2, LFE/3, BL/4, BR/5, SL/6, SR/7, Sum/Avg.
- **Mac:** same names. The default system stream is a stereo mixdown, so C, LFE, BL, BR, SL, SR read 0 there; with an
  `ID` naming a multichannel device the number is the position in that device's stream (device order, not Windows'
  speaker order). Mono inputs answer L, R and C with their only channel.
- **Why:** macOS mixes apps to stereo for the global tap.
- **Skin impact:** 5.1 / 7.1 meters stay at 0 unless the skin names a multichannel device.
- **Status:** partial

#### RMS and Peak (`RMSAttack`, `RMSDecay`, `RMSGain`, `PeakAttack`, `PeakDecay`, `PeakGain`)
- **Windows:** the intent is documented (square, average, root; attack / decay interpolation times), not the formula.
- **Mac:** 5 ms slices drive a one-pole follower with the attack time while rising and the decay time while falling;
  × gain, clipped to 0…1. A full-scale sine reads 0.707 (RMS) / 1.0 (Peak). With no audio for 0.1 s values decay
  instead of freezing; when a capture stops they reset to 0.
- **Why:** time-constant followers are the standard meaning of attack / decay times.
- **Skin impact:** needle speeds may differ slightly from Windows.
- **Status:** emulated

#### FFT, Bands and Sensitivity
- **Windows:** FFTSize, FFTOverlap (Hann window), FFTIdx, Bands (log-spaced), FreqMin / FreqMax, Sensitivity (dB range),
  FFTAttack / FFTDecay.
- **Mac:** Hann-windowed vDSP FFT (non-power-of-two sizes are handled; FFTSize ≤ 65536; computed at most ~60 times
  per second). Bands integrate the power spectrum over each log-spaced band, per octave, so pink noise draws a flat
  line and the level does not depend on the number of bands. Values = `1 + (dB + 10) / Sensitivity`, clipped to 0…1
  (a calibration choice tuned on typical music). Attack / decay are applied to the displayed 0…1 values. FFTFreq uses
  the stream's sample rate; BandFreq is the band's geometric centre.
- **Why:** the manual does not define the reference level or how bins are combined.
- **Skin impact:** bar heights may be somewhat taller or shorter than on Windows for the same music; adjust
  `Sensitivity`. Band labels may differ by up to half a band.
- **Status:** emulated

#### `Type=Format`, `DeviceStatus`, `DeviceName`, `DeviceID`, `DeviceList`
- **Windows:** format text, status 0 / 1, name / ID, a list of device IDs.
- **Mac:** Format like `48000 Hz, 32-bit float, 2 channels`; DeviceStatus 1 while capturing or while system audio
  waits for sound (also while a refused permission is suspected: the device is there), else 0; Mac device names and
  UIDs, available even before capture; DeviceList has one `UID: Name` per line.
- **Why:** these formats are not documented.
- **Skin impact:** different wording; skins that parse the Windows list format will not match.
- **Status:** emulated

#### `Type=MacPermission`: a missing permission
- **Windows:** no counterpart; Windows asks for no permission to capture audio.
- **Mac:** 1 while a refused permission keeps the stream silent, 2 while macOS waits for an answer (the microphone's
  prompt), else 0; the string names it (`System Audio Recording`, `Screen Recording`, `Microphone`). A refused
  microphone or Screen Recording is known when the capture starts. A refused System Audio Recording is a tap that
  carries only digital silence: when a tap carries nothing else at two looks 10 s apart while the same app plays
  each time (an app with a Dock icon, its helpers included; not daemons or agents), and no system-audio tap has
  carried sound since Deskset started, `MacPermission` reads 1 and the skin gets a compatibility note. It holds while
  the tap waits for sound and in the next taps, until one carries sound (cleared within 10 s). While it holds and an
  app plays, every look (10 s) takes a new tap for the first 3 minutes; then the tap is kept, with new ones about
  4 min 40 s and 9 min 40 s after the verdict, and none after that until another app plays (which starts it all
  again). Leaving or quitting System Settings, macOS's permission prompt going away, and Deskset becoming active or
  inactive take a new tap at once (never on a tap younger than 2 s), so a permission given there reaches the capture
  within seconds. `DeviceStatus` stays 1.
- **Why:** Deskset extension: without it a skin can only say "nothing playing" when the permission is missing. The
  quick new taps: an ad-hoc build that lost its grant stayed still for minutes after the user allowed it again.
- **Skin impact:** none for skins that do not use it. It is a suspicion: an app that sends only digital silence to
  its output from the moment Deskset starts looks the same. Deskset's Spectrum (card and strip) and Studio VU show
  "Allow System Audio Recording" (before macOS 14.2 "Allow Screen Recording") and open Privacy & Security.
- **Status:** Mac-only

### 10.2 Win7Audio (volume, mute, output device)

#### The plugin and its values
- **Windows:** controls the default Windows output endpoint; number = volume 0–100; string = device name.
- **Mac:** the default Core Audio output device (`Win7AudioPlugin`, `.dll`, `Plugins\…`, `Win7Audio`); no permission.
  Number = volume in whole percent, **−1 while muted** (what skins test for), 100 for a device without a volume
  control (HDMI, some USB DACs); string = the Mac device name. Commands update the shown value at once and reach the
  device asynchronously; fast repeated commands (a scroll wheel) build on each other.
- **Why:** −1 for muted is not in the manual but is what skins rely on.
- **Skin impact:** identical for skins written against the real plugin.
- **Status:** emulated

#### Commands
- **Windows:** SetVolume, ChangeVolume, ToggleMute, ToggleNext, TogglePrevious, SetOutputIndex.
- **Mac:** all of them. Results are clipped to 0…100; formulas are accepted. A device without a mute control is muted
  by setting its volume to 0 and restoring it. `Mute` / `Unmute` are accepted too. Device switching sets the macOS
  default output; `SetOutputIndex` is 1-based; an index out of range is ignored (logged). Unknown commands are logged.
- **Why:** the manual gives neither the device order nor the index base (judgment calls).
- **Skin impact:** device order differs from Windows; skins with hard-coded indices point to the Mac's devices.
- **Status:** emulated

### 10.3 AppVolume (third-party, per-app audio)

#### App list, volume, peak and mute
- **Windows (plugin README):** per-app sessions with their own volume, peak and mute.
- **Mac:** the list is Core Audio's audio clients (macOS 14.2+): Dock apps, plus other playing processes with
  `IgnoreSystemSound=0`; names are executable names. **Volume** is always 1.0 (0 while muted) and `SetVolume` is
  refused — macOS has no per-app volume. **Peak** comes from a process tap of that app (System Audio Recording; only
  in skin windows, so a render reads 0).
  **Mute** creates a muted tap that silences the app until unmuted or Deskset quits. Browsers play through helper
  processes, which are listed only with `IgnoreSystemSound=0`.
- **Why:** macOS has per-app taps but no per-app volume.
- **Skin impact:** per-app volume sliders do nothing; before macOS 14.2 the list is empty. Unloading or refreshing
  the skin does not unmute an app it muted (as on Windows); macOS has no mixer to unmute it from, so it plays again
  when a skin unmutes it or Deskset quits.
- **Status:** partial

### 10.4 Music players: NowPlaying, iTunes, WebNowPlaying, MediaKey

#### How the Automation permission is used
- **Windows:** no equivalent.
- **Mac:** before the first Apple Event to a *running* player, Deskset checks the permission and lets macOS show its
  prompt; only an explicit refusal stops polling that player, and it is re-checked every 30 s so granting it later
  works without a restart. Players are never launched by polling.
- **Why:** macOS privacy protection for Apple Events.
- **Skin impact:** a one-time "Deskset wants to control Music / Spotify" prompt.
- **Status:** emulated

#### NowPlaying: `PlayerName`
- **Windows:** AIMP, CAD (foobar2000, MusicBee…), iTunes, Winamp, WMP, Spotify, WLM, or `[MainMeasure]`.
- **Mac:** only Music.app and Spotify can be read. `Spotify` prefers Spotify; every other name prefers Music.app.
  **Whichever is playing** is shown: the preferred player when it plays, otherwise another playing player, otherwise
  the last one shown if paused, and so on. `[MainMeasure]` references work (up to 8 levels). A player name without a
  Mac version (Winamp, foobar2000, AIMP, WMP, MusicBee…) adds a compatibility note saying which player is shown instead.
- **Why:** those are the scriptable players on macOS; a Windows skin hard-codes a player the Mac user may not use.
- **Skin impact:** skins written for any player work with whatever the user plays on the Mac.
- **Status:** emulated

#### NowPlaying: other players (QQ Music, NetEase Cloud Music, browsers, VLC…)
- **Windows:** only the players listed above are supported either.
- **Mac:** not read. They have no scripting interface, and since macOS 15.4 the system-wide Now Playing information
  (what Control Center shows) can only be read by Apple-signed processes. Deskset does not work around this restriction
  (for example through an Apple-signed helper such as `osascript` or `perl`), because it circumvents a platform privacy
  restriction Apple can close at any time.
- **Why:** no public API; the private one is restricted by the system.
- **Skin impact:** while only such a player plays, NowPlaying measures are empty and skins show their placeholder.
- **Status:** not supported

#### NowPlaying: `PlayerType` values
- **Windows:** Artist, Album, Title, Number, Year, Genre, Cover, File, Duration, Lyrics, Position, Progress, Rating,
  Repeat, Shuffle, State, Status, Volume.
- **Mac:** all of them. Duration / Position `MM:SS` (`H:MM:SS` from one hour, judgment call), interpolated between
  polls; Rating = Music's stars (Spotify has none: 0); Status = 1 while the app runs; Genre, Year, Lyrics: Music only;
  File = the track's file path ("" for streams); `CoverPath` accepted as a synonym; automatic MaxValue for Progress,
  Volume, Rating, State and Position / Duration.
- **Why:** macOS player data.
- **Skin impact:** identical for Music.app; Spotify lacks genre / year / lyrics / rating (as on Windows).
- **Status:** identical (Music) / partial (Spotify)

#### NowPlaying: `PlayerType=MacPermission` (refused Automation)
- **Windows:** no counterpart; Windows players need no permission.
- **Mac:** about the player the measure would show: the preferred player while it runs, else the other one. 1 while
  that player runs and has refused Automation, 2 while it has not been asked yet (macOS's prompt may be on screen),
  else 0; so the other player's refusal counts only while the preferred player is closed. It stays 0 while the
  measure shows another player's track, and for a refused player that is closed. The string is the player
  the number is about (`Music`, `Spotify`; with 0, the player the measure shows). Reading it never asks; a refusal is
  re-checked every 30 s, so allowing it later brings it back to 0. WebNowPlaying accepts it too.
- **Why:** Deskset extension: a refused player looks closed to every other PlayerType, so a skin could only say "not
  playing".
- **Skin impact:** none for other skins. Deskset's media widgets show "Allow Access" and open Privacy & Security ›
  Automation (`x-apple.systempreferences:com.apple.preference.security?Privacy_Automation`).
- **Status:** Mac-only

#### NowPlaying: lyrics and cover art
- **Windows:** lyrics are downloaded from a lyrics website; Cover is a path to an image file.
- **Mac:** lyrics are the ones stored with the track in Music.app (no web lookup). Covers (Music's artwork or
  Spotify's artwork URL) are written to `~/Library/Caches/Deskset/NowPlaying/` with a new file name per track
  (including `.webp` / `.avif` images and embedded `.ogg` cover art); "" while
  there is no cover, so `Substitute="":"#@#NoCover.png"` works. A local file's cover is Music's artwork. For tracks
  streamed from Apple Music, Music's artwork arrives seconds late or not at all and right after a track change is often
  the previous track's picture, so they are looked up at once with Apple's public iTunes Search API (artist + title;
  the user's storefront, then Taiwan for Chinese names or the US; romanized and Traditional/Simplified names match;
  the title or album must match too, so another song of the artist is never shown).
  Music's artwork is the fallback: asked for over 30 s, a picture it gave for another album's track is ignored, and
  its picture is checked again later. The lookup sends the artist and title of the playing track to Apple — for
  streamed tracks and files without artwork, only while a skin shows a cover. Off with
  `defaults write app.deskset.Deskset OnlineCoverLookup -bool NO`; `NowPlayingDebug` logs every cover step.
- **Why:** no scraping of a third-party site; players hand out data, not files; Music's artwork of streamed tracks is
  late, missing or stale.
- **Skin impact:** lyrics are empty for tracks without embedded lyrics and for Spotify; covers of streamed tracks
  appear about 1–3 s after the track changes.
- **Status:** partial (lyrics) / identical (cover; emulated for streamed Apple Music tracks)

#### NowPlaying: polling, TrackChangeAction, PlayerPath, commands
- **Windows:** each update reads the player; TrackChangeAction on a new track; PlayerPath launches the player;
  Play, Pause, PlayPause, Stop, Next, Previous, OpenPlayer, ClosePlayer, TogglePlayer, SetPosition, SetRating,
  SetShuffle, SetRepeat, SetVolume.
- **Mac:** one shared background poller, once a second, only for running players and only while a skin needs data
  (paused after 30 s without readers); values appear one update after loading. TrackChangeAction runs on a real track
  change (not for the first track, not on stop). PlayerPath is used only when it names a Mac `.app`. All commands work;
  Spotify: Stop = pause, no ratings; playback commands never launch a closed player. Deskset intentionally keeps
  AppleScript / `NSWorkspace` `OpenPlayer`, `ClosePlayer` and `TogglePlayer` support for `PlayerName=Spotify`.
- **Why:** Apple Events are slow and must never block the skins.
- **Skin impact:** data can be up to one second old (position is interpolated).
- **Status:** emulated

#### NowPlaying: strings between the measure's updates
- **Windows:** GetString is called on demand; when a NowPlaying string is refreshed between the measure's own updates
  is not documented, but song-information skins rely on it (Monstercat Visualizer reads its title every 10–20 s and
  shows a new track at once).
- **Mac:** NowPlaying, iTunesPlugin and WebNowPlaying strings read by meters, section variables and Lua are the
  player's current data, Substitute included; the number, IfConditions, IfMatch, OnChangeAction and TrackChangeAction
  follow the measure's updates. A disabled or paused measure keeps the string meters last saw. Judgment: every string
  follows the player, whatever the UpdateDivider.
- **Why:** a new track would otherwise show 10–20 s late in such skins.
- **Skin impact:** title, artist and cover follow a track change within about a second; position strings change every
  second even on a measure updated every few seconds.
- **Status:** emulated

#### iTunes plugin (deprecated `iTunesPlugin`)
- **Windows:** `Command=Get…` values and bang commands for iTunes; DefaultArtwork.
- **Mac:** the same values and commands from Music.app (or Spotify, by the "whichever is playing" rule);
  Bitrate, BPM, SampleRate, Size, Comment, Composer, EQ come from Music only; Power = open / quit; ToggleiTunes hides or
  shows Music; `Command=<bang>` measures run their bang for `!CommandMeasure M ""` and the old `!PluginBang`;
  DefaultArtwork is the placeholder returned when a track has no cover (judgment call).
- **Why:** iTunes became Music.app.
- **Skin impact:** old iTunes skins (PogPack's music tabs) work with Music.app.
- **Status:** identical

#### WebNowPlaying (third-party)
- **Windows:** a browser extension sends web players' media (YouTube, SoundCloud, Spotify web…).
- **Mac:** the browser extension is not supported (a compatibility note says so); the measures show Music.app / Spotify
  instead. All PlayerTypes and
  bangs work (Player = "Music" / "Spotify"; the Repeat bang cycles off → all → one; thumbs up / down set 5 / 1 stars).
- **Why:** the extension protocol is not publicly documented; web media is not readable without private APIs.
- **Skin impact:** WebNowPlaying skins work as Music / Spotify widgets, not for browser media.
- **Status:** partial

#### MediaKey
- **Windows:** sends multimedia keys: NextTrack, PrevTrack, Stop, PlayPause, VolumeMute, VolumeDown, VolumeUp.
  Rainmeter 5.0 also provides `!SendKey` with seven corresponding media/volume key names.
- **Mac:** with the Accessibility permission (which Deskset never requests), real media-key events are posted, reach
  whatever app plays and show the volume HUD. Without it (the default), track keys go to Music / Spotify via
  Automation and volume keys change the default output device directly (±2 % per key, mute toggles, raising the
  volume unmutes; no HUD). Stop always goes to the player (Mac keyboards have no Stop key). Also accepted: `Next`,
  `Prev`, `Previous`, `PreviousTrack`, `Play`, `Pause`, `Mute`.
  `!SendKey` uses the same sender without requiring a measure: MediaNextTrack, MediaPrevTrack, MediaStop,
  MediaPlayPause, VolumeMute, VolumeDown and VolumeUp only. Unknown names or extra arguments send nothing; recording
  produces no system effects. The extra MediaKey measure aliases do not apply to SendKey.
- **Why:** posting keyboard events requires Accessibility on macOS.
- **Skin impact:** without Accessibility the track keys control only Music / Spotify (not browsers).
- **Status:** emulated

### 10.5 WiFiStatus

#### SSID and LIST (Location Services)
- **Windows:** SSID of the current connection; LIST of visible networks (styles 0–7, limit).
- **Mac:** CoreWLAN. macOS returns network names only to apps with **Location Services** permission, asked the first
  time an SSID / LIST measure loads; without it SSID and LIST are empty. No "connecting…" state. The list comes from
  the system's latest scan (Deskset forces an active scan only once, then at most every 5 minutes — scanning disturbs
  calls and games); one line per SSID, strongest first; quality written `[80%]`.
- **Why:** macOS privacy; scanning is slow and disruptive.
- **Skin impact:** a Location Services prompt; the list can lag a few minutes behind reality.
- **Status:** emulated

#### Quality, TXRate, RXRate, Encryption, AUTH, PHY, WiFiIntfID
- **Windows:** quality in percent, TX / RX rates, cipher, authentication, PHY type, interface index.
- **Mac:** Quality = 2 × (RSSI + 100) clamped to 0–100 (judgment call); TXRate = link rate; **RXRate = TXRate**
  (macOS reports one rate); Encryption / AUTH mapped from macOS's combined security mode (rare Windows values never
  appear); PHY 802.11a/b/g/n/ac/ax/be; values refreshed off the main thread at most every 2 s and appear one measure
  update after loading.
- **Why:** CoreWLAN exposes RSSI, one rate and a combined security mode.
- **Skin impact:** RXRate equals TXRate; a measure with a large UpdateDivider shows 0 until its second update.
- **Status:** emulated (RXRate partial)

### 10.6 InputText

#### The input box
- **Windows:** a free-floating edit box at the measure's X / Y / W / H; incompatible with Stay Topmost skins.
- **Mac:** a native text field in a borderless non-activating panel over the skin: the app you were in stays in front
  and gets the keyboard back. It follows the skin if it moves. Judgment calls: TopMost unset = just above the skin;
  missing W = the rest of the skin's width; missing H = the font's line height + 6.
- **Why:** skin windows cannot host a text field.
- **Skin impact:** works on Stay Topmost skins, unlike Windows.
- **Status:** emulated

#### Options, keys, commands
- **Windows:** SolidColor, FontColor, FontFace, FontSize, StringStyle, StringAlign, DefaultValue, Password,
  InputLimit, InputNumber, TopMost, FocusDismiss, OnDismissAction; Enter submits, Escape dismisses, Ctrl+Enter new
  line; `$UserInput$`, `ExecuteBatch`.
- **Mac:** all options (read when the bang runs; fonts resolved like String meters). Ctrl+Enter or Option+Enter
  inserts a line break (one character). FocusDismiss=1: clicking elsewhere or ⌘Tab dismisses; FocusDismiss=0: clicks
  in Deskset's windows are swallowed, but clicks in other apps cannot be blocked on macOS. Batches ask all inputs first,
  then run all commands; Escape cancels the whole batch and runs OnDismissAction.
- **Why:** macOS cannot disable the mouse globally.
- **Skin impact:** minor.
- **Status:** emulated

### 10.7 Window, desktop and color plugins (third-party)

#### FrostedGlass
- **Windows:** DWM accent behind the whole skin window: Blur, Acrylic, Mica, MicaAcrylic, MicaAlt, Backdrop…; corners
  and borders on Windows 11.
- **Mac:** macOS vibrancy (NSVisualEffectView) in a child window behind the skin, following its frame, level and
  alpha. Blur → HUD material, Acrylic → popover + tint, Mica → under-window background, MicaAcrylic → sidebar + tint,
  MicaAlt → window background; Backdrop types = a plain color. Rounded corners 8 / 8 / 4 points clip the skin (and its
  MacGlass) too;
  square borders have no shadow; DarkMode forces the dark appearance; MicaOnFocus shows the flat material while the
  skin is not the key window; `Effect=` is ignored; "Reduce transparency" turns the blur solid. All commands work.
  `!DisableMeasure` keeps the effect until refresh (use `DisableBlur`).
- **Why:** macOS has no DWM accents; materials are the native equivalent.
- **Skin impact:** the look is close but not identical; the blur is not visible in `--render` images; during a fade the
  blur fades in steps.
- **Status:** emulated

#### Chameleon
- **Windows:** colors from the wallpaper (`Type=Desktop`) or an image (`Type=File`): Background1/2, Foreground1/2,
  Light1–4, Dark1–4, Average, Luminance.
- **Mac:** the wallpaper of the skin's screen (a folder of rotating wallpapers → its first image) or the file,
  sampled in the background when it changes. Colors come from Deskset's own clustering (the plugin's algorithm is not
  documented). A dynamic wallpaper (Sonoma…) is judged by its light or dark picture, as the appearance is. A wallpaper
  kept in Desktop, Documents, Downloads, iCloud Drive or on another volume is never read (macOS would ask first): the
  fallback colors apply. ContextAwareColors and ForceIcon are ignored; wallpapers that are not image files (Aerials,
  downloaded `.madesktop` ones) give the fallback colors.
- **Why:** no access to the plugin's method; no prompt for a folder the person did not give Deskset.
- **Skin impact:** colors are similar in spirit, not identical.
- **Status:** emulated

#### Chameleon `CropDesktop=Skin` (the wallpaper under the skin)
- **Windows:** no counterpart (`CropDesktop` is 1 or 0).
- **Mac:** a `Type=Desktop` parent samples only the part of the wallpaper under the skin window, laid on the screen as
  macOS lays it (Fill, Fit, Stretch, Center), from the window's place (no screen capture), and again as soon as the
  window has stopped moving; when the colors change, its children update at once (except `UpdateDivider=-1`), so their
  OnChangeAction runs. `CropX/Y/W/H` win over it.
- **Why:** Deskset extension: a skin without a card must judge the wallpaper actually behind it.
- **Skin impact:** not available in Rainmeter; the skin still loads there. Details: [`compat/media-ui.md`](compat/media-ui.md).
- **Status:** Mac-only

#### IsFullScreen
- **Windows:** 1 when the focused window is full screen; string = its process name (`chrome.exe`).
- **Mac:** 1 when the frontmost app's window covers the primary display (native full screen and borderless games; a
  "zoomed" window is not full screen); string = the app's executable name (`Safari`). No permission needed.
- **Why:** macOS names apps differently.
- **Skin impact:** `IfMatch=chrome.exe` tests never match; full-screen detection works.
- **Status:** partial

#### GetActiveTitle
- **Windows:** the focused window's title.
- **Mac:** the window title with Accessibility (or the window name with Screen Recording) — neither is requested by
  Deskset; otherwise the frontmost app's name.
- **Why:** window titles are private data on macOS.
- **Skin impact:** shows the app name unless the user grants a permission.
- **Status:** partial

#### SysColor
- **Windows:** Windows system colors (accent, window, highlight, button face, …).
- **Mac:** mapped to macOS semantic colors for the current light / dark appearance (accent → accent color, highlight →
  selected content background, window → window background, text → label color, …); `DWM_OPAQUE_BLEND` = 1 when
  "Reduce transparency" is on.
- **Why:** Windows color slots do not exist on macOS.
- **Skin impact:** accent-colored skins follow the Mac accent color.
- **Status:** emulated

### 10.8 Weather and sun (Deskset extensions)

Rainmeter has no weather plugin; Windows skins scrape weather sites with WebParser. Deskset adds two plugins of its
own. Details, every option and Type: [`compat/weather.md`](compat/weather.md).

#### `Plugin=MacWeather`
- **Windows:** no counterpart; skins read weather web sites with WebParser (most of those services have shut down).
- **Mac:** forecasts from MET Norway's Locationforecast 2.0 for any place: one measure with `Location=` (a town such as
  `Oslo, NO` or `Springfield, IL`, `latitude,longitude`, `auto`, or `timezone`), others with `Parent=` and `Type=` (Temperature,
  FeelsLike, High, Low, Condition, Symbol, SymbolPalette, Humidity, Pressure, UVIndex, WindSpeed, WindCardinal,
  Beaufort, Precipitation, PrecipitationChance, ThunderChance, TemperatureColor, TemperatureCurve, Time, Sunrise,
  Sunset, Place, UpdatedAt, Status, Attribution, LocationSource…), `Hour=` 0–47 or `Day=` 0–9. `Units=Auto` follows the Mac's Temperature setting and
  region; `Metric`, `Imperial` and per-quantity overrides. `Decimals`, `UnavailableText`, `TimeZone` (hours from UTC
  without this Mac's summer time, unlike the Time measure, unless `DaylightSavingTime=1`), `Format`, `ScaleColor` (one
  color for every TemperatureColor instead of the scale); FinishAction,
  OnConnectErrorAction, OnLocationErrorAction; `!CommandMeasure … Refresh` / `Locate`; section variable functions
  `[&M:Now(Humidity)]`, `[&M:Hour(3, Temperature)]`, `[&M:Day(1, High)]`. Days run midnight to midnight in the
  place's time zone.
- **Why:** Deskset extension: the scraped services are gone; MET Norway's data is free for any use, without a key.
- **Skin impact:** skins written for Deskset get weather; Windows skins cannot use it.
- **Status:** Mac-only

#### Places, `Location=auto` and `Location=timezone`
- **Windows:** n/a.
- **Mac:** place names are looked up **on the Mac** in a bundled table of towns of 15,000 people or more (GeoNames),
  also by their other names (older and other-language names, other scripts; Chinese in Traditional and Simplified
  alike); a country or region after a comma narrows the search; smaller places use coordinates. Every coordinate is
  rounded to two decimals (about 1 km) before it is used or sent. `auto` asks for Location Services once (reduced
  accuracy), only for skins in skin windows; the fix is rounded, kept in memory only, never logged or cached. Refused:
  `Status` 5 and a compatibility note that goes away once allowed. `timezone` is the city of this Mac's time zone
  from the same table (Asia/Shanghai → Shanghai, Asia/Kolkata → Kolkata; for a zone named after no town in the table,
  the nearest town keeping its time to the zone's place in macOS's time zone database), without Location Services;
  zones without a city (UTC, `Etc/…`, Antarctica) give `Status` 3. `Type=LocationSource` says where the place came
  from (4, "TimeZone"), so a skin can ask "Not your city?".
- **Why:** privacy; no online geocoder fits; weather on a first run without a prompt.
- **Skin impact:** a one-time prompt for `auto`; small villages need coordinates; the time zone's city is only a guess.
- **Status:** Mac-only

#### Requests, cache, states and credit
- **Windows:** n/a.
- **Mac:** one HTTPS request per place for all skins, as MET Norway's terms ask: the app's name and contact in the
  User-Agent, no request before the data's `Expires` (and never more often than every 30 minutes, plus a random 1–10
  minutes), conditional requests, backoff after errors, nothing while the Mac sleeps or while no skin in a skin window
  shows the place; at most 8 places. Typed places are cached in `~/Library/Caches/Deskset/Weather`. `Type=Status`
  tells Ready, Loading, Stale (old data shown), NoLocation, PlaceNotFound, LocationDenied, LocationUnavailable,
  NotCovered, Refused, RateLimited, Offline, TurnedOff, Preview (previews and `--render` never request anything) and
  TooManyPlaces. MET Norway's data is CC BY 4.0: `Type=Attribution` gives "Based on data from MET Norway", and the
  right-click menu of every skin with a MacWeather measure has that credit (it opens api.met.no) and the time of the
  data. MET Norway receives the Mac's IP address and the rounded coordinates; `defaults write app.deskset.Deskset
  WeatherEnabled -bool NO` turns all requests off.
- **Why:** a free shared service with published rules; the licence asks for credit.
- **Skin impact:** data is refreshed about every 30–40 minutes; `Refresh` retries at once only after a network failure
  and cannot poll faster.
- **Status:** Mac-only

#### `Plugin=MacSun`
- **Windows:** n/a.
- **Mac:** sunrise, sunset, solar noon, civil / nautical / astronomical dawn and dusk, golden hour, day length, how far
  the day has gone, the sun's height and direction, midnight sun and polar night, and the moon's phase — worked out
  on the Mac (NOAA's solar equations, the mean lunar month), for `Location=` as above, `Day=` −1…30. No network. It
  also works in previews and `--render`.
- **Why:** clock skins want sun times without an account or a network.
- **Skin impact:** none for Windows skins.
- **Status:** Mac-only

#### Weather icons
- **Windows:** skins ship their own icon images, named after their service's codes.
- **Mac:** `Type=Symbol` gives an SF Symbol name for each of MET's 83 weather codes (day and night forms, all on
  macOS 13): `ImageName=sf:%1` draws it (see [SF Symbols as images](#sf-symbols-as-images-imagenamesfcpufill)),
  `MacSymbolRendering=Multicolor` in color. `Type=SymbolCode` gives MET's own code for skins with their own images.
  `Type=SymbolPalette` (and `Hour(n, SymbolPalette)`, `Day(n, SymbolPalette)`) gives the colors for
  `MacSymbolRendering=Palette`, one per layer of the current symbol by what it shows: clouds, moons, snow and lightning
  `PaletteInk`, the sun `PaletteSun`, rain and sleet drops `PaletteRain` (defaults: Multicolor's Dark Mode white,
  yellow and cyan), set once on the measure with the place.
- **Why:** no image files to ship; palettes because Multicolor clouds are white on any background.
- **Skin impact:** none.
- **Status:** Mac-only

---

## 11. WebParser and the skin installer

### 11.1 WebParser

WebParser follows the manual, including Rainmeter 5.0's `JsonPointer` (RFC 6901 JSON Pointer extraction on parent and
child measures; `JsonPointer=1` parses JSON without selecting a value), the `!WebParser:Refetch` /
`!WebParser:ClearResults` bangs (with `!WebParser:UpdateData` / `!WebParser:ResetData` retained as deprecated
aliases for pre-RC2 compatibility), and encoding detection of local `file://` URLs with `CodePage=0`; the regular expressions are PCRE
patterns translated to ICU (see
[Actions, bangs, Substitute and regular expressions](#actions-bangs-substitute-and-regular-expressions)). The notes
below come from the implementation notes of the WebParser work and its review, checked against the current code.

#### Values of parents and children (judgment calls)
- **Windows:** the manual does not say what `StringIndex=0`, an empty RegExp or a failing child give, nor how a string
  becomes a number; Rainmeter 5.0 adds `JsonPointer`.
- **Mac:** StringIndex 0 (the default) is the whole match; without a RegExp or `JsonPointer` the whole text is the
  value; `JsonPointer` extracts scalars or compact JSON subtrees from the parent's JSON text before or instead of
  `RegExp`; the number is the leading number of the string ("23.5°C" → 23.5). A child whose RegExp fails keeps
  its old value, like the parent; a StringIndex pointing at a capture that does
  not exist empties that child and everything below it (the lookahead tip's "null value"). All values of a tree are set
  before any action runs.
- **Why:** the manual is silent on the legacy edge cases; 5.0 options follow the 5.0 manual.
- **Skin impact:** none for skins that work on Windows.
- **Status:** identical (judgment calls)

#### Disabled and paused children (judgment call)
- **Windows:** "The values of child WebParser measures are a function of the parent measure, and are only updated when
  the parent is"; the manual does not say what a child that is disabled or paused at that moment gets. Skins enable a
  child in the parent's FinishAction (Monstercat Visualizer's update checker does) and expect it to show what the
  parent has just read.
- **Mac:** such a child still gets its values when the parent reads the resource (a `Download=1` child still
  downloads) and shows them at its first update once it runs again. A WebParser measure that is disabled or paused
  when the skin loads still reads its own options once, so that its parent knows it; options changed while it is
  disabled are read when it runs again and apply from the parent's next read, like `!SetOption` on a child.
- **Why:** the manual is silent; this is what such skins need.
- **Skin impact:** none for skins that work on Windows.
- **Status:** identical (judgment call)

#### Actions and errors
- **Windows:** FinishAction, OnRegExpErrorAction, OnConnectErrorAction, OnDownloadErrorAction.
- **Mac:** each measure with a RegExp or `Download=1` runs its own actions; plain children run none. A failed
  connection runs OnConnectErrorAction; for page fetches any HTTP response counts as connected (a 404 body is parsed
  and the RegExp usually fails → OnRegExpErrorAction); for downloads an HTTP error runs OnDownloadErrorAction.
- **Why:** follows the manual's OnRegExpErrorAction text.
- **Skin impact:** none expected.
- **Status:** identical

#### Network behaviour
- **Windows:** default User-Agent "Rainmeter WebParser plugin"; flags such as IgnoreCertName / IgnoreCertDate; a global
  `[WebParser]` section in Rainmeter.data.
- **Mac:** the default User-Agent is "Deskset WebParser" (skins can set their own `UserAgent`). IgnoreCertName and
  IgnoreCertDate are refused — certificate checks stay on — and listed as compatibility notes. HTTP → HTTPS redirects
  are always followed, HTTPS → HTTP only with IgnoreHTTPRedirect; ProxyServer without a port uses 80; the global
  `[WebParser]` section is not supported. Plain `http://` URLs work. URLs are encoded more thoroughly than the
  manual lists (to avoid double encoding by macOS).
- **Why:** the product must not present itself as Rainmeter; certificate checks protect users.
- **Skin impact:** skins that rely on invalid certificates cannot fetch those pages.
- **Status:** emulated / partial (certificate flags)

#### Text decoding
- **Windows:** `CodePage`, `DecodeCharacterReference`, `DecodeCodePoints`.
- **Mac:** CodePage=0 detects a byte-order mark, then valid UTF-8, then the HTTP charset, then the ANSI fallback;
  character references use the HTML 4 names plus `&apos;` (numeric 128–159 read as Windows-1252).
- **Why:** leniency for real web pages.
- **Skin impact:** none expected.
- **Status:** identical

#### Local files, `Debug2File`, `UpdateRate`
- **Windows:** `file://` may read any path; Debug2File writes a dump; UpdateRate counts updates between fetches.
- **Mac:** in the app, `file://` may read only files inside the Skins folder and Deskset's settings folder
  (`#SETTINGSPATH#`), after following links; other paths behave like missing files (logged). Debug2File must be
  inside the Skins folder (else `WebParserDump.txt` in the skin folder), written as UTF-8. UpdateRate ≤ 0 fetches once
  and then only on `!CommandMeasure … Update`.
- **Why:** a skin that reads private files could send them elsewhere in another WebParser's URL.
- **Skin impact:** skins that parse files outside the Skins folder get nothing.
- **Status:** partial

### 11.2 Skin installer

Deskset installs more kinds of packages than Rainmeter does, so older skins can be installed in one step. Details:
[`compat/installer.md`](compat/installer.md).

| Input | Rainmeter (Windows) | Deskset (Mac) |
| --- | --- | --- |
| `.rmskin` made by the Skin Packager (ZIP + footer + `RMSKIN.ini`) | installed | installed |
| `.rmskin` with the footer but without `RMSKIN.ini` | refused | refused (unless it holds a `Rainstaller.cfg`) |
| Legacy Rainstaller `.rmskin` (no footer, `Rainstaller.cfg`) | refused since 2.3 / 2.4 | installed |
| Plain ZIP renamed `.rmskin`, or a `.zip`, with `RMSKIN.ini` | refused since 2.3 | installed |
| Plain ZIP without a manifest | manual installation | installed (root configs detected) |
| An extracted folder | manual installation | installed (copied, never moved) |
| A download ZIP that wraps one `.rmskin` | extract, then install | installed in one step |
| A ZIP holding several `.rmskin` files | extract, install each | refused, naming the packages |
| `.rar`, `.7z` | manual installation | not supported — extract first, then install the folder |

#### Opening packages in the app
- **Windows:** double-clicking a `.rmskin` runs the Skin Installer; other formats are installed by hand.
- **Mac:** `.rmskin` files, ZIP archives and folders can be double-clicked (`.rmskin` only — Deskset is its default
  app), opened with "Open With → Deskset", dropped on the app icon or the Manage window, or chosen with Install Skin….
  Deskset never becomes the default app for ZIP archives or folders. Several items are installed one after another. A
  folder that is, contains or lies inside the Skins folder is refused before anything is copied (skins placed there
  by hand appear after Refresh All).
- **Why:** most download sites hand out ZIPs or folders.
- **Skin impact:** skins that need "extract into Documents\Rainmeter\Skins" on Windows install with one click.
- **Status:** emulated

#### The confirmation and what happens after installing
- **Windows:** the installer lists package information and components; users can skip the requested skin or layout
  load and change Advanced → Backup skins before installing.
- **Mac:** the confirmation shows the header, name, author, version, configs, layouts, fonts and plugin warnings.
  Load included skins and Apply included layout control the package's requested post-install action; Advanced →
  Backup skins defaults to on. Choices reset for each package. Applying a layout closes old skins before replacing
  files and captures their post-close settings for `@Backup`. Otherwise, previously running skins in replaced roots
  reload their original variants if still present, except the config selected for the author-requested target.
  That target loads once only when selected.
- **Why:** package installation and post-install loading are separate choices.
- **Skin impact:** skins can be installed without activating the author's target; other running variants restore.
- **Status:** emulated

#### Package formats (plain ZIPs, footer, wrapper folders)
- **Windows:** "As of version 2.3, Rainmeter will not install a normal ZIP file changed to the .rmskin extension";
  the packager puts `RMSKIN.ini` at the top.
- **Mac:** a file without the footer is accepted when it is a ZIP (with RMSKIN.ini, with Rainstaller.cfg, or with
  neither); a file *with* the footer must contain a manifest (a missing one means a damaged package). The manifest is
  looked for at the top and below up to three single wrapper folders (loose read-me or preview files beside them do
  not matter). Bytes between the ZIP and the footer are ignored.
- **Why:** many packages on skin sites are hand-zipped or made for the old Rainstaller (judgment call).
- **Skin impact:** packages that Rainmeter 4 refuses install on the Mac.
- **Status:** emulated

#### Extraction safety
- **Windows:** not documented.
- **Mac:** before anything is written the ZIP directory is checked: absolute paths, drive letters, `..`, NUL bytes
  and symbolic links are refused, as are archives over 200 000 entries or 4 GB; extraction is watched for ZIP bombs
  (300 s timeout). Links, special files and `__MACOSX` are removed; names with `\` become folders; non-UTF-8 names
  are read as code page 437; the download's quarantine flag is passed on so Gatekeeper keeps checking anything a skin
  launches. A ZIP that lists no `.ini` (and no `Rainstaller.cfg` or wrapped `.rmskin`) is refused before extraction.
- **Why:** macOS security; skins never need links.
- **Skin impact:** a package containing symbolic links (even harmless ones) is refused. Very old packages may show odd
  characters in folder names on Macs set to some languages.
- **Status:** emulated

#### Hidden files
- **Windows:** "The Skin Packager will ignore any hidden files or folders".
- **Mac:** names starting with `.`, `__MACOSX`, and Windows' hidden `desktop.ini`, `Thumbs.db`, `ehthumbs.db` are never
  installed; backups keep everything.
- **Why:** same rule; ZIPs made on macOS and Windows carry such debris.
- **Skin impact:** none.
- **Status:** identical

#### RMSKIN.ini and the header image
- **Windows:** the manual documents the packager's fields but not the key names; the header must be a 400×60 `.bmp`;
  the installer refuses packages whose minimum Rainmeter / Windows version is not met.
- **Mac:** `[rmskin]` keys Name, Author, Version, LoadType, Load, VariableFiles, MergeSkins (also `Merge`),
  MinimumRainmeter, MinimumDeskset, MinimumWindows (UTF-8 / UTF-16 / ANSI). A `MinimumRainmeter` newer than 5.0.3 (any
  revision of 5.0.0–5.0.3 counts as supported; legacy packages' `MinRainmeterVer` too) or a `MinimumDeskset` newer than the running
  Deskset release adds a warning to the install confirmation, but the package can still be installed. `MinimumWindows`
  is ignored. `RMSKIN.bmp` is shown when it is a real bitmap of at most 4096 px (exact size not required).
- **Why:** Deskset implements Rainmeter 5.0's skin features, so a package asking for a newer release may use something
  missing; refusing it outright would also block skins that do not need it. Windows versions mean nothing on macOS.
- **Skin impact:** packages made for a newer Rainmeter install after the warning; unsupported features degrade and are
  reported by the engine.
- **Status:** identical / emulated (minimum Rainmeter version warns instead of refusing) / not supported (minimum
  Windows version)

#### Skin Packager (Create .rmskin Package…)
- **Windows:** Manage's "Create .rmskin package..." button: step 1 asks for Name, Author, Version, one root config
  folder, layouts and plugins (both the 32-bit and 64-bit DLLs; choosing one looks for the other by swapping `32bit` /
  `64bit` in its folder); step 2 for the output folder (the Desktop), what to load after installation and the minimum
  Rainmeter version, and on its Advanced tab a 400×60 `.bmp` header, Variables files and Merge skins (not both). Load
  previous restores the last settings of a package (Shift deletes an entry); Back returns to step 1. Hidden files and
  folders are left out; the file is saved as `Name_Version.rmskin`.
- **Mac:** the same steps, options, checks and file name; the button is the box icon next to "Create new skin" above
  Manage's skin list (it starts with the selected skin's root config), keeping the bottom bar narrow enough. The package installs with Deskset's installer
  (checked by the self-tests); it has not been installed on a Windows desktop yet. Choices made for Windows:
  `RMSKIN.ini` is UTF-16 LE with a BOM and CRLF line ends; file names are stored in Unicode normal form C with the ZIP
  UTF-8 flag; the archive has no `__MACOSX` folder or other Mac metadata. The Packager window (`680×400`, minimum
  `600×370`) shows full 32-bit/64-bit plugin paths with hover tooltips and opens file choosers at the selected paths. Hidden means a name starting with `.`,
  Windows Explorer's `desktop.ini` / `Thumbs.db`, or Finder's hidden flag; symbolic links are left out and listed
  after the package is made. The minimum Rainmeter version defaults to 5.0, the Rainmeter release whose skin features
  Deskset implements; no minimum Windows version is written (Rainmeter 5.0 removed that option). The Windows plugin
  version is read from each DLL's PE header (also `x86` / `x64` folders). Empty Name, Author and Version are filled from
  the folder name and its first skin's `[Metadata]`, and "Load skin" starts with that skin (judgment calls). Load
  previous is kept in Deskset's preferences, one entry per package name, at most 20.
- **Why:** Windows reads INI files in UTF-16 or its ANSI code page, and unzip tools read names without the UTF-8 flag
  in a legacy code page; macOS hands out decomposed names and links that Windows cannot recreate.
- **Skin impact:** skin authors can package on the Mac. Windows desktop installation is still to be compared.
- **Status:** emulated

#### Root configs, backups and Merge skins
- **Windows:** one root config per package; Backup skins controls replacement backups; Merge skins does not remove
  unrelated files or back up the root config.
- **Mac:** every folder in `Skins/` except `@Vault` installs as a root config. With Backup skins enabled, replacement
  moves the old folder to `Backups/<RootConfig>` (then `(2)`, `(3)`…); disabling it skips the permanent skin backup.
  Staging and failed-swap rollback remain active. Modern `RMSKIN.ini` MergeSkins packages replace packaged files,
  retain unrelated files and create no skin backup regardless of the checkbox. Legacy Rainstaller merge can still
  retain a backup. Existing layout backups remain separate from the skin-backup choice.
- **Why:** modern rules follow the installer options; legacy compatibility and multi-root packages remain supported.
- **Skin impact:** modern merge packages no longer create an extra skin backup; replacement backups can be disabled.
- **Status:** emulated; Windows layout-backup scope and legacy combinations remain unverified. See
  [details](compat/installer.md#replacing-an-installed-skin-and-backups).

#### Variables files
- **Windows:** existing variable values are kept; Merge skins takes precedence; without a backup the option is skipped.
- **Mac:** modern `RMSKIN.ini` packages preserve listed variables only with skin backup enabled, a backup directory
  provided and Merge skins off. Shared `[Variables]` keys keep their exact values; layout, comments, new keys, other
  sections, encoding and `@Include…` options come from the package. Legacy Rainstaller preservation rules remain
  unchanged, including preservation without backup or during legacy merge.
- **Why:** modern backup and merge selections determine preservation; legacy behavior stays separate.
- **Skin impact:** modern merge or backup-disabled installs use the package's variable values.
- **Status:** emulated (modern rules); legacy preservation remains a compatibility difference.

#### Plugins, add-ons and `@Vault`
- **Windows:** plugin DLLs go to the Plugins folder and are archived in `@Vault`; legacy `Addons\` programs are
  installed.
- **Mac:** DLLs are never installed or archived; the confirmation lists them and warns that skins using them show no
  data. Add-on programs are never installed (noted). A package's `@Vault` is merged into `Skins/@Vault` without
  replacing files.
- **Why:** Windows DLLs and programs cannot run on macOS.
- **Skin impact:** parts of skins that rely on unsupported plugins stay empty; buttons that launch add-on tools do
  nothing.
- **Status:** not supported (plugins, add-ons) / partial (`@Vault`)

#### Layouts and loading after installation
- **Windows:** layouts are installed and can be applied; users can skip the author's requested skin or layout load.
- **Mac:** layouts install with their `[Rainmeter]` options removed. Apply included layout closes old skins before
  replacing files, then loads the installed layout; `@Backup` captures post-close settings with the old variant list.
  A close timeout cancels installation before replacement. Clearing the checkbox installs the layout only.
  Load included skins similarly controls `LoadType=Skin` + `Load=Config\File.ini`; clearing it restores previously
  running variants without activating the package's requested target.
- **Why:** post-install layout application shares the existing layout coordinator without restarting the Mac process.
- **Skin impact:** suites can be installed without automatically loading their skin or layout.
- **Status:** emulated

#### Fonts
- **Windows:** legacy packages' `Fonts\` folder was installed into `Windows\Fonts` (no longer since 2.4); only
  `@Resources\Fonts` is loaded automatically; a font next to the skins must be installed by the user.
- **Mac:** TrueType / OpenType fonts from the package's `Fonts/` folder, loose at the top of the package, in a root
  config's own `Fonts/` folder, or loose next to its `.ini` files are copied into that root config's
  `@Resources/Fonts` (never replacing an existing font). Nothing is installed system-wide. Windows bitmap (`.fon`,
  `.fnt`) and Type 1 fonts are not installed.
- **Why:** the manual step a Windows user would do, done automatically; system-wide installation would change every
  app's font list (judgment call).
- **Skin impact:** eClock, HDD Usage Bars, Elegant Watch, Mnml Drives and PogPack show their intended fonts without a
  manual step. The fonts are not available to other Mac apps.
- **Status:** emulated

#### Legacy Rainstaller packages
- **Windows:** used by Rainstaller (Rainmeter 1.x–2.3); current Rainmeter refuses them.
- **Mac:** `Rainstaller.cfg` is read like RMSKIN.ini: Name, Author, Version, `MinRainmeterVer` (not enforced),
  `Merge=1`, `KeepVar` (keeps the user's variables in every `.ini` / `.inc`, or in a listed set of files),
  `LaunchType` / `LaunchCommand` (Theme / Layout → load a layout; Load / Skin / Config or a bang such as
  `!ActivateConfig` → load a skin; running programs is never done). `Themes\<name>\Rainmeter.thm` becomes a layout.
  `AdminRights` and `RainmeterFonts` are ignored.
- **Why:** the keys are undocumented; the mapping follows their names and real packages (judgment call).
- **Skin impact:** legacy packages install with their name, version, merge and load settings.
- **Status:** emulated

#### Plain archives and folders (no manifest)
- **Windows:** manual installation: extract, locate the skin folder (maybe inside a `Skins` folder), move it to
  Skins, refresh.
- **Mac:** the same steps, automated: a `Skins` folder (at the top or under up to three wrapper folders) makes the
  archive a package; an archive whose top has `.ini` files or `@Resources` is one root config named after the
  archive; otherwise each top folder with skins is a root config (a single folder is taken as a wrapper only when a
  folder below it has `@Resources` or is named by the skins' `#SKINSPATH#Name\` paths). Read-me files and previews
  outside root configs are left out. With exactly one skin it is loaded after installing. A folder is copied, never
  moved; a folder inside the Skins folder is refused. Reinstalling from a plain archive replaces the root config like
  a `.rmskin` without Variables files: the old version, with any settings the user changed in its files, goes to
  Backups.
- **Why:** judgment call; the manual only says the folder may be nested.
- **Skin impact:** most "extract to Skins" archives install correctly. Known misreadings (the skins still run, only
  their config names differ): a wrapper without `@Resources` or `#SKINSPATH#` hints is kept as an extra level; an
  archive of a root config's *contents* without `@Resources` splits into several root configs; a ZIP of a layout
  folder installs as a root config.
- **Status:** emulated

#### Interrupted installation
- **Windows:** not documented.
- **Mac:** if the app is killed mid-install, hidden `.deskset-install-*` / `.deskset-old-*` folders can remain in the
  Skins folder; they are not deleted automatically because `.deskset-old-*` may hold the only copy of a skin.
- **Why:** safety over tidiness.
- **Skin impact:** none (hidden folders are not scanned).
- **Status:** emulated

---

## 12. Real-world test results

Fifteen popular third-party skin packages (390 skin files) were rendered headlessly with the current build on
2026-09-24 and compared with a first round made before Lua, the bundled plugins and the latest engine fixes existed.
The skins were tested locally only; none of them is distributed with Deskset. Raw numbers:
[`compat/retest-2026-09-24.md`](compat/retest-2026-09-24.md).

**Method.** Each skin was loaded, updated 3 times 300 ms apart and drawn to a PNG (`Deskset --render`), 10 at a time,
each with a 30-second limit — once as is and once with generated demo audio and a demo "now playing" track (so
visualizers and player skins show something without a permission prompt). All 15 original downloads were also
installed with the installer into a temporary Skins folder and rendered from there. The main pass used the build
of 2026-09-24 before the app and engine wiring were merged; a second pass with both merged gave the same picture (see
the last row of the table).

### 12.1 Numbers

| | First round | Now |
| --- | --- | --- |
| Skin files rendered | 390 | 390 |
| Crashes / timeouts | 0 / 0 | 0 / 0 (also 0 / 0 with demo audio, and 0 / 0 for the 390 installed copies) |
| Compatibility notes (lines) | 614 | 9 |
| Skins with at least one note | 339 | 6 |
| Error lines in the skin logs | 20 | 6 (skin mistakes, dead web services, and PogPack rendered from its extracted folder without installing it) |
| Packages the installer accepts | 13 of 15 | 15 of 15 |
| With the app and engine wiring merged | — | 390 of 390 rendered, 0 crashes / timeouts (also with demo audio); 11 notes in 8 skins: the 9 above plus 2 new notes that the skins' Winamp player has no Mac version; no spurious MeterStyle warnings |

Compatibility notes by cause:

| Note | First round | Now |
| --- | --- | --- |
| Lua scripts (`Measure=Script`) not supported | 286 | 0 |
| MeterStyle does not exist (skin mistakes, now log lines only) | 182 | 0 |
| InputText not supported | 41 | 0 |
| CoreTemp Windows-only | 20 | 0 |
| FrostedGlass Windows-only | 17 | 0 |
| WiFiStatus Windows-only | 12 | 0 |
| NowPlaying not supported | 11 | 0 |
| Win7AudioPlugin Windows-only | 8 | 0 |
| RecycleManager Windows-only | 7 | 0 |
| Registry Windows-only / value not available | 6 | 2 (two video-memory values) |
| PingPlugin not supported | 5 | 0 |
| PerfMon Windows-only / counter not available | 3 | 1 (`Current Bandwidth`) |
| PowershellRM (third-party Windows plugin) | 3 | 3 |
| ActiveNet (third-party Windows plugin) | 2 | 2 |
| AudioLevel, iTunes, ActionTimer, AdvancedCPU, QuotePlugin, RunCommand, UsageMonitor, SysInfo `DOMAINWORKGROUP` | 10 | 0 |
| MSI Afterburner (third-party Windows plugin) | 1 | 1 |

### 12.2 Package by package

| Package (skins) | Result now | What still differs, and why |
| --- | --- | --- |
| **CoreLoads** (1) | Per-core loads and graphs work (were empty) | The empty lower half is the skin's own design (cores 3–6 are commented out). Its temperature measure, which no meter shows, read 0 (no sensors then; it reads the Mac's since 2026-09-26, see below). |
| **Elegant Watch** (1) | Correct time (hands were stuck at 12); its font installs with the package | None |
| **EasyInfo** (1) | Full layout with its colors (was grey with wrong colors): LED clock, CPU bars and graphs, memory, disk | CPU frequency read 0.000 GHz and core temperatures 0 (no sensors then; both work since 2026-09-26, see below); its "Digital-7 Mono" font is not in the package, so the LED digits use a fallback font (also on Windows without that font). |
| **Enigma** (308) | Lua-driven parts now work: month and week calendars, notes, feed readers' status, taskbar widths and alignments, clocks, volume, now playing, Trash count, Wi-Fi quality, top processes, picture gallery (from `~/Pictures`) | Weather, location, sunrise / sunset and world-city data stay empty because the Yahoo weather service the skins use no longer exists (same on Windows). Feed readers need the user's feed URLs. Launchers point at Windows programs. The external IP appears once its web request returns (~2 s). |
| **FluentDash11** (17) | CPU and GPU name ("Apple M4 Pro"), no more collapsed rows, settings buttons, network, RAM, disks, system info; frosted glass | CPU speed read 0.0 GHz and temperatures 0 °C, GPU clock and fan were empty (MSI Afterburner plugin) and GPU usage 0 % (no sensors then; all read the Mac since 2026-09-26, see below; VRAM stays 0); adapter rows of the 2- and 3-adapter network skins overlap (they rely on the PowershellRM plugin, and the skin sets text on a meter name that does not exist); D:, E:, F: repeat the startup disk. |
| **HDD Usage Bars** (4) | The three-drive variant now shows three drives in the right places; with the installer its pixel font installs and the result matches the author's screenshot | Every drive letter shows the startup disk. |
| **HMNmeter2 / Network Meter** (3) | Live rates, peaks and totals (were empty), ping, external IP (after ~2 s) | ActiveNet (Windows plugin) → MAC address and adapter details stay "Asking Hardware"; `Current Bandwidth` reads 0; the IP-location service returns nothing; the skin's Windows adapter name falls back to the active interface. |
| **Mini Weather** (1) | Unchanged | No weather: the weather.com XML service it uses was shut down (same on Windows). |
| **Mnml Drives** (2) | Works; the legacy Rainstaller package now installs, with its pixel font | Drive letters show the startup disk. |
| **Nelamint** (13) | Player (track, cover), visualizer, CPU, RAM, disks, clock, links, settings | Weather empty (weather.com XML service shut down); Wi-Fi reads 0 in a 3-update test because of its `UpdateDivider=4` (fills in the app). |
| **PogPack 1.3** (26) | The legacy package now installs as the root config `PogPack` with its three fonts and its theme as a layout; installed, every tab shows its art, fonts and values (system, battery, garbage, signal, volume, music controls) | At the original test date the layout was not applied (current support: [Layouts](compat/layouts.md)); the Windows add-on (configuration tool) is not installed; weather is empty (the weather.com XML service was shut down); the music minute counter shows nothing because the skin's formula names a meter instead of a measure (skin bug, same on Windows); the music tabs show data only while Music or Spotify runs. |
| **Simple Clean** (8) | Greeting with the user's name (showed the raw section variable), player and visualizer, clocks, settings | Weather empty (weather.com XML service shut down); menu entries that launch Windows programs do nothing. |
| **Simplistic Analog Clock** (2) | Correct time (hands were wrong) | None |
| **cpu meter** (1) | Works with its bundled script font | The text is cut off when the CPU value gains a digit after loading: the skin has no `W` or `DynamicWindowSize` (same rule as in Rainmeter). |
| **eClock** (2) | The long shadow is drawn correctly (was scattered); installed with the new installer, its font is copied into `@Resources` and the render matches the author's preview image | Rendered straight from the extracted folder it uses a fallback font, because its font file sits next to the skins (Windows users install it by hand). |

### 12.3 What the remaining differences come from

| Cause | Examples |
| --- | --- |
| Windows-only plugin DLLs | PowershellRM, ActiveNet (FluentDash11, HMNmeter2). MSI Afterburner (FluentDash11 GPU) was one until Deskset began to emulate it on 2026-09-26 |
| Data macOS does not expose | Video memory: its size, which FluentDash11 GPU reads from the Windows registry, and its clock (Apple silicon's GPU uses the unified memory). Temperatures, the CPU clock on Apple silicon and GPU usage and clocks were here too until 2026-09-26; they now come from the Mac's sensors |
| Web services that no longer exist | Yahoo weather (Enigma), the weather.com XML service (Mini Weather, Nelamint, PogPack, Simple Clean); a skin rewritten with `Plugin=MacWeather` (§10.8) gets weather again |
| Skin mistakes (same on Windows) | A formula naming a meter (PogPack), "mm" printed twice in an uptime text (Enigma), text set on a missing meter (FluentDash11) |
| Things the user configures | Feed URLs, launcher targets, weather location codes |
| Test-window timing only | Slow web requests (external IP) and large `UpdateDivider` values fill in after a few seconds in the app |

No crash, hang or timeout was found, and no remaining difference was traced to a Deskset rendering bug. The only
engine quirk seen in the main pass — MeterStyle names built from section variables (Enigma's reader and notes tabs)
logging "MeterStyle … does not exist" at load although the style is found and drawn correctly — no longer happens
with the engine wiring merged.

**Since then (2026-09-26): hardware sensors.** CoreTemp, SpeedFan, MSI Afterburner, PowerPlugin's CPU speed and the
thermal / GPU counters now read the Mac's sensors (§9.3). Rendered again locally on an M4 Pro: EasyInfo shows its CPU
clock (4.5 GHz) and core temperatures, FluentDash11 CPU its speed and temperature, FluentDash11 GPU its clock, fan
speed, temperature and GPU memory in use, and its GPU usage is the Mac's (0 % while the GPU is idle); its VRAM clock
stays 0 MHz and its total VRAM 0 GB (unified memory). CoreLoads' core temperature has a reading too, though no meter of
the skin shows it.

**Re-rendered on 2026-09-27** with the same method (without the demo-audio and installer passes): 390 of 390
rendered, 0 crashes / timeouts, 10 notes in 8 skins — PowershellRM (three FluentDash11 skins), ActiveNet (two
HMNmeter2 skins, one of them also `Current Bandwidth`), the Winamp player of Nelamint and Simple Clean, and the two
Windows registry video-memory values of FluentDash11 GPU. The MSI Afterburner note is gone. Where Deskset has no Full
Disk Access, PogPack's Garbage skin also notes that its Trash size needs it (§4).

**Re-tested on 2026-09-28** after the new drawing path (skin windows keep pictures of the meters that did not change),
reading legacy ANSI files in the code page of the user's language, and logging Windows programs instead of opening
them: every pass (plain, demo audio, English and Chinese language, installed copies, and a slower one with 5 updates
a second apart) rendered 390 of 390 with no crash and no hang (60-second limit); 11 notes in 9 skins — the 10 of
2026-09-27 and the Trash note. The drawing check (`Deskset --verify-drawing-cache`) found no frame that differs from a
full drawing in any of the 390 skins. On a Chinese-language Mac none of the corpus's 162 legacy ANSI files decodes as
GBK, so they read as before. Two bugs found by the run were fixed: the drawing check skipped skins that sit directly
in their root config folder, and a RecycleManager Size measure placed after a Count measure never read the Trash size
at a one-second update (PogPack's Garbage). Raw numbers: [`compat/retest-2026-09-28.md`](compat/retest-2026-09-28.md).

---

## 13. Known gaps and what is planned

| Gap | Status | Notes |
| --- | --- | --- |
| Hardware sensors (temperatures, fans, power, clocks) | emulated | Read directly without privileges (§9.3); Apple documents none of them, the values are approximations; M1–M3 and Intel Macs untested; HWiNFO skins still read nothing |
| Layouts: wallpaper mapping and Windows parity checks | partial | Save/load, `!LoadLayout` and installer application are implemented; see [remaining limits](compat/layouts.md) |
| Initial `!SetAnchor` timing | partial | Dynamic anchors are implemented; exact first-frame scheduling and commands before initial meter geometry remain unverified ([App](compat/app.md#dynamic-anchors-setanchor)) |
| Animated cursors (`.ani`, BUSY, WAIT) | partial | The first frame is shown, without animation |
| WindowMessage, VirtualDesktops | not supported | No macOS counterpart |
| Other Windows plugin DLLs | not supported | Values 0 / empty, a note in the skin's Compatibility Notes |
| Per-app volume (AppVolume `SetVolume`) | not supported | macOS has no per-app volume |
| Browser media (WebNowPlaying extension) | not supported | Music and Spotify are shown instead |
| Lua `os.execute` shell commands | partial | `os.execute` only opens files and URLs; use RunCommand |
| `.rar` / `.7z` packages | not supported | Extract first, then install the folder |
| Windows icon fonts (Segoe MDL2 / Fluent Icons) | not supported | Ship an icon font or images in `@Resources` |
| Exotic PCRE features (recursion, backtracking verbs) | partial | Common patterns work |

---

## 14. Sources and method

- The Rainmeter manual: <https://docs.rainmeter.net/manual/> (skins, variables, formulas, meters, measures, plugins,
  bangs, distributing and installing skins), its tips pages and the version history.
- Public READMEs and usage pages of third-party plugins (AppVolume, WebNowPlaying, FrostedGlass, Chameleon, SysColor,
  IsFullScreen, GetActiveTitle, Mouse and its version 2, Slider). MSI Afterburner's plugin has none: its names come
  from public skins and from the monitoring names MSI Afterburner lists (public guides).
- Apple documentation for Core Audio, CoreWLAN, AppKit, ScreenCaptureKit and AppleScript dictionaries of Music and
  Spotify.
- Observation of real skins and their authors' screenshots, tested locally only.

Deskset is a clean-room implementation: no Rainmeter or plugin source code was read or used. "Rainmeter" is a
trademark of its owners; Deskset is an independent product that is compatible with Rainmeter skins.

Per-area notes, updated as the code changes: [`compat/engine.md`](compat/engine.md), [`compat/lua.md`](compat/lua.md),
[`compat/plugins.md`](compat/plugins.md), [`compat/audio.md`](compat/audio.md), [`compat/media-ui.md`](compat/media-ui.md),
[`compat/installer.md`](compat/installer.md) and [`compat/app.md`](compat/app.md). These files and this document
describe the current behaviour.
