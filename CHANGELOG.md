# Changelog

[简体中文](CHANGELOG.zh-CN.md)

## 1.3.0

This release extracts Deskset's Rainmeter rendering pipeline into the reusable `DesksetRender` SwiftPM library, isolates pre-release preview builds from stable releases, expands automated compatibility coverage across nested includes and `.rmskin` packages, and verifies standalone release boundaries in CI.

### Added

- **Reusable `DesksetRender` library.** Extracted the AppKit Rainmeter skin session, drawing, mountable canvas view, and deterministic bitmap rendering pipeline into the `DesksetRender` SwiftPM library product, consumed directly by the `Deskset` app and verified with an independent SwiftPM consumer test (`scripts/test-render-consumer.sh`).
- **Isolated preview release channel.** Added release-channel classification (`scripts/release-channel.sh`) and workflow guards so pre-release tags (`-beta`, `-rc`) publish exclusively as GitHub pre-releases without modifying stable `README` download links, website release metadata, or Homebrew cask versions.
- **Standalone artifact verification.** Added `scripts/verify-standalone-boundaries.sh` to validate SwiftPM products, zero external dependencies, `Info.plist` document and UTI declarations, and `Deskset.app` bundle layout across `arm64` and `x86_64` CI builds.

### Changed and improved

- **Expanded Rainmeter compatibility corpus.** Added a 12-fixture compatibility test suite (`TestSkins/CompatCorpus/`) covering clocks, string formatting, local images, progress bars, overlapping coordinates, nested `@Include` chains, variable precedence, `#@#` resource paths, update cadence, refresh behavior, interactive actions, and multi-variant `.rmskin` packages.
- **Verified source locations across nested includes.** Expanded `SkinFileLoader` and inspector self-tests to confirm accurate file paths and 1-based line numbers for sections and options loaded from nested `@Include` files.

### Known limitations

- Windows-only plugin DLLs and Windows programs launched by skins cannot run on macOS; `Manage → Game mode`, command-line `[!Launch][!Bang]...` arguments, and `#SETTINGSPATH#Crashes\` automatic crash dumps remain unimplemented.
- Hardware sensor readings vary by Mac model and remain close approximations, and Windows fonts are replaced by similar Mac fonts.
- Skin Studio and compatibility notes remain in English; UI strings across all 38 languages have not yet been reviewed by native speakers on Weblate.
- Packages created with Skin Packager and detailed Windows parity edge cases remain pending comparison on a Windows desktop.

### Upgrading

- Your skins, saved layouts, and settings are preserved when upgrading from 1.2.0 or earlier. Choose **Update** in the update notice or **Check for Updates…** in the Deskset menu, run `brew upgrade --cask deskset` if installed with Homebrew, or download the disk image for your Mac. Still supports macOS 13 and later on Apple silicon and Intel Macs.

[Full changelog](https://github.com/jokyme/Deskset/compare/v1.2.0...v1.3.0)

## 1.2.0

This release introduces a redesigned Widget Library with live skin previews, a refreshed app icon and menu bar popover, reorganized Settings, New Skin, and Skin Packager windows, and a Developer mode toggle for streamlined skin menus.

### Added

- **Visual Widget Library.** Replaced the Manage window's outline view with a full-height sidebar (**Installed**, **Loaded Skins**, **Favorites**, **Layouts**, folder filters, and a full-width **Install Skin…** button), `⌘K` search, a two-column live-preview card grid with inline variant selectors, persistent Favorite, Edit, and Settings actions, instant hover tooltips, and a per-skin **Settings** sheet covering position, transparency, hover and fade duration, coordinates and display monitor, exact zoom (`1%` or `Control` + `10%`), load order, metadata, and compatibility notes.
- **Menu bar popover and new brand icon.** Updated the app icon, menu bar template glyph, maintenance mark, and disk image artwork. Left-clicking the menu bar icon opens **Widget Library** directly; right-clicking opens a compact popover with **Widget Library**, **Install Skin…**, **Settings…**, **Check for Updates…** (with an orange version badge when an update is available), **About Deskset**, and **Quit Deskset**, while preserving Control-click for **Debug** and `!TrayMenu` compatibility.
- **Developer mode toggle.** Added **Developer mode** in **Settings ▸ Debug & Log** (enabled by default) and the app menu. Turning it off streamlines skin right-click menus to show custom skin actions directly at the top level alongside **Variants**, **Settings**, **Compatibility Notes**, **Edit Skin…**, **Manage Skin…**, and **Unload Skin**, while holding `Option` (`⌥`) on right-click temporarily expands the full developer menu.
- **`MinimumDeskset` package version field and install warning.** Skin Packager now writes `MinimumDeskset` (defaulting to the running Deskset version while retaining `MinimumRainmeter=5.0`), and the installer warns on confirmation when a package requests a newer Deskset release than the one installed.

### Changed and improved

- **Reorganized Settings, New Skin, and Skin Packager.** Consolidated **Settings** into **General** (with a three-card Appearance selector), **Desktop & Skins**, **Editor**, **Debug & Log**, and **About Deskset** (routing all About entry points and `!About` into Settings and returning to **General** after closing). Redesigned **New Skin** and **Skin Packager** with matching full-height sidebars, grouped cards, and crisp Light Mode surfaces.
- **Local-only thumbnail previews and background efficiency.** Off-screen Widget Library thumbnails render local skin resources (including two-stage `FileView` icons) without starting remote HTTP/HTTPS `WebParser` transfers or `PingPlugin` probes, cache unloaded `[Metadata]` reads, and defer library model rebuilds while the window is closed.

### Fixed

- **Widget Library section filtering and active variants.** Switching sections clears stale folder filters, keeps **Loaded Skins** aligned with the currently running `.ini` variant when skins are loaded externally, and preserves scroll position when changing variants in place.
- **Pending skin load handoff ordering.** Fixed a read-order race in `SkinRuntime` so peer and window bangs following `!ActivateConfig` or `!Skin:Load` wait reliably for the scheduled load.

### Known limitations

- Windows-only plugin DLLs and Windows programs launched by skins cannot run on macOS; `Manage → Game mode`, command-line `[!Launch][!Bang]...` arguments, and `#SETTINGSPATH#Crashes\` automatic crash dumps remain unimplemented.
- Hardware sensor readings vary by Mac model and remain close approximations, and Windows fonts are replaced by similar Mac fonts.
- Skin Studio and compatibility notes remain in English; new UI strings across all 38 languages have not yet been reviewed by native speakers on Weblate.
- Packages created with Skin Packager and detailed Windows parity edge cases remain pending comparison on a Windows desktop.

### Upgrading

- Your skins, saved layouts, and settings are preserved when upgrading from 1.1.1 or earlier. Choose **Update** in the update notice or **Check for Updates…** in the Deskset menu, run `brew upgrade --cask deskset` if installed with Homebrew, or download the disk image for your Mac. Still supports macOS 13 and later on Apple silicon and Intel Macs.

[Full changelog](https://github.com/jokyme/Deskset/compare/v1.1.1...v1.2.0)

## 1.1.1

This release fixes tile menus and default shortcuts in the Stationery Launcher, keeps menu and system bangs in action order on skin threads, and improves multi-display positioning when Save Position is off.

### Added

- **Bundled Launcher shortcuts.** Stationery › Launcher now includes Apple-signed **Lock Screen** and **Do Not Disturb** shortcuts for one-click import in macOS Shortcuts on first use, updated automatically for existing Stationery installations.
- **Install with Homebrew.** Deskset can now be installed and updated through the official Homebrew tap (`brew install --cask jokyme/tap/deskset`).

### Changed and improved

- **Skin context menu layout.** Moved **Zoom** into the **Settings** submenu right below **Position**, matching Rainmeter 5.0.
- **`!SetWallpaper` responsiveness.** `!SetWallpaper` immediately marks the desktop picture as changed so `Chameleon` measures re-read the wallpaper on their next update without waiting for the two-second poll.

### Fixed

- **Menu and system bang ordering.** `!SkinMenu`, `!SkinCustomMenu`, `!TrayMenu`, `!SetClip`, and `!SetWallpaper` now capture menu items in place and suspend the remaining bangs of the current action on skin threads until the menu closes or the pasteboard or wallpaper finishes updating, without blocking other skins. Right-clicking a tile in Stationery › Launcher opens the tile's own menu (**Open**, **Show in Finder**, **Rename…**, **Change Item…**, **Remove Item**) instead of the card menu.
- **Display changes with `SavePosition=0`.** Connecting, disconnecting, or resizing displays now re-evaluates saved `WindowX` and `WindowY` coordinates (including `@N` monitor selectors, percentages, edge modifiers, and anchors) when `Save Position` is off and no session drag has occurred, while keeping unsaved session moves clamped to active displays without writing them to disk.

### Known limitations

- Windows-only plugin DLLs and Windows programs launched by skins cannot run on macOS; `Manage → Game mode`, command-line `[!Launch][!Bang]...` arguments, and `#SETTINGSPATH#Crashes\` automatic crash dumps remain unimplemented.
- Hardware sensor readings vary by Mac model and remain close approximations, and Windows fonts are replaced by similar Mac fonts.
- Skin Studio and compatibility notes remain in English; Debug and Packager strings across all 38 languages have not yet been reviewed by native speakers on Weblate.
- Packages created with Skin Packager and detailed Windows parity edge cases remain pending comparison on a Windows desktop.

### Upgrading

- Your skins, saved layouts, and settings are preserved when upgrading from 1.1.0 or earlier, and Stationery's bundled Launcher shortcuts are added automatically. Choose **Update** in the update notice or **Check for Updates…** in the Deskset menu, run `brew upgrade --cask deskset` if installed with Homebrew, or download the disk image for your Mac. Still supports macOS 13 and later on Apple silicon and Intel Macs.

[Full changelog](https://github.com/jokyme/Deskset/compare/v1.1.0...v1.1.1)

## 1.1.0

This release brings Deskset into alignment with Rainmeter 5.0 across the engine, measures, rendering, desktop host UI, Debug window, Skin Studio, and compatibility documentation, while preserving macOS enhancements and existing skin compatibility.

### Added

- **Application themes (`UITheme`).** Choose System, Light, or Dark appearance in Settings (`UITheme=0|1|2`), applied live across Manage, Settings, About, Debug, Packager, New Skin, Code Editor, Skin Studio windows, menus, alerts, and skin tooltips. `UITheme` and `DisableAutoUpdate` are preserved across ordinary layout loads.
- **Screen capture overlay for `Plugin=Mouse`.** Added `!Mouse:StartCapture` and `!Mouse:StopCapture` with `CaptureOverlayColor` and `CaptureOverlayCursorName` (default `ARROW`).
- **Audio activity actions.** Added `OnAudioStartAction` and `OnAudioEndAction` on `AudioLevel` parent measures when non-silent audio capture begins or falls silent.
- **Visibility & environment extensions.** Added window occlusion detection to drive `Update=... | Invisible ...` and `OnVisibilityChangeAction`, canonical `OnDisplayMetricsChangeAction` (retaining `OnDisplayMetricsChange`), `[%Variable]` environment variable lookup with nested resolution, and `#CRLF#` expansion in `!WriteKeyValue`.
- **Meters inspector & localization in Debug.** Debug → Skins now lists Meters alongside Measures and Variables with `Edit meter` / `Edit variable` shortcuts and `⌘R` refresh, Log adds severity icons, and Debug, the Watch editor, and Skin Packager are localized across all 38 languages.

### Changed and improved

- **Reorganized Settings & tray menu.** Settings is structured into **User interface**, **General**, and **Skins** (moving Reset statistics to **Debug → Network**), and standalone `Open Log` is removed from the menu bar menu.
- **Debug tab ordering & Plugins list.** Debug tabs follow `Log`, `Skins`, `Plugins`, `Display`, and `Network`; `Plugins` excludes the built-in 5.0 measures promoted from legacy plugins.
- **Promoted built-in measures & Skin Studio updates.** Updated EditorSchema, LiveOptions, IniHighlighter, IniDiagnostics, BangCatalog, and Skin Studio completions for `SVG`, `TextEdit`, `StringAlign=Justify*`, `LineJoin`, `ARROW` capture cursor choice, the 19 promoted 5.0 built-in measures (retaining legacy `*Plugin` aliases), `@Inherit` on both measures and meters, `[%EnvVar]` highlighting, and `SVGImage` / `@Inherit` diagnostics.
- **Skin Packager & Update checks.** Expanded the Packager window (`680×400`, minimum `600×370`), added full 32-bit/64-bit plugin path display with hover tooltips, and opened file choosers at the currently selected paths. Automatic update checks wait 5 minutes after startup, sync `DisableAutoUpdate` and `DisableVersionCheck`, and skip re-prompting for a version dismissed with Cancel until a newer release appears.
- **NowPlaying covers & Spotify control.** Added `.webp`, `.avif`, and embedded `.ogg` cover decoding while intentionally preserving `OpenPlayer`, `ClosePlayer`, and `TogglePlayer` controls for Spotify on macOS.
- **DragDrop, UsageMonitor & legacy WebParser bangs.** Added a 20 ms `OnOverAction` hover timer and `[$File]` substitution to DragDrop, initial sampling in `UsageMonitor` before `UpdateDivider` skips later cycles, and backward-compatible support for `!WebParser:UpdateData` / `!WebParser:ResetData` alongside `!WebParser:Refetch` / `!WebParser:ClearResults`.

### Fixed

- Fixed `[$SkinPhysical*]` and `[$DisplayPhysical*]` scaling so values multiply by display backing scale independently of skin zoom.
- Disabled per-skin `Draggable`, `Click Through`, and `Keep on Screen` menu/state toggles while a skin is selected.
- Interpolated consecutive window fades smoothly from current visual alpha instead of resetting, applied immediate dimension updates in `Meter:SetW` / `SetH`, aligned `string.uc*` UTF-8 locale behavior, fixed `TextEdit` `InitialText` live patching, and aligned `StringAlign=Justify*` and Shape/Line `LineJoin` rendering.

### Known limitations

- Windows-only plugin DLLs and Windows programs launched by skins cannot run on macOS; `Manage → Game mode`, command-line `[!Launch][!Bang]...` arguments, and `#SETTINGSPATH#Crashes\` automatic crash dumps remain unimplemented.
- Hardware sensor readings vary by Mac model and remain close approximations, and Windows fonts are replaced by similar Mac fonts.
- Skin Studio and compatibility notes remain in English; new Debug and Packager strings across all 38 languages have not yet been reviewed by native speakers on Weblate.
- Packages created with Skin Packager and detailed Windows parity edge cases remain pending comparison on a Windows desktop.

### Upgrading

- Your skins, saved layouts, and settings are preserved when upgrading from 1.0.0. Choose **Update** in the update notice or **Check for Updates…** in the Deskset menu, or download the disk image for your Mac. Still supports macOS 13 and later on Apple silicon and Intel Macs.

[Full changelog](https://github.com/jokyme/Deskset/compare/v1.0.0...v1.1.0)

## 1.0.0

Deskset 1.0 is the first stable release: the complete Rainmeter experience, as it is on Windows, running natively on the Mac. Little changes on the surface since 0.6.1; the version marks that what the 0.x releases built up — the skin engine, the Stationery widgets, the Skin Studio, layouts, in-app updates and 38 languages — is complete enough to rely on.

### Who this release is for, and what comes next

- **1.0.0 is for Rainmeter users coming from Windows.** It gives you the complete Rainmeter experience you know from Windows, with your skins running natively on the Mac.
- **The releases after it turn to the Mac itself.** The interface, ease of use and how Deskset fits macOS will be refined step by step. If you are a Mac user new to Rainmeter, use the latest release available rather than 1.0.0.

### Deskset 1.0 at a glance

- **Desktop widgets for the Mac.** The bundled Stationery collection: clocks, calendars, weather, system monitors, music controls, a vinyl turntable, an audio spectrum, photos, notes, to-do lists, timers and folder launchers, with light and dark looks, several sizes, and English and Chinese labels.
- **Runs Rainmeter skins, including Rainmeter 5.0.** Double-click a `.rmskin` package, or open a `.zip` or skin folder with Deskset. Meters (including SVG graphics and TextEdit inputs), measures, formulas, variables, bangs, mouse actions, drag-and-drop, Lua scripts and all but two of Rainmeter's bundled plugins run natively on macOS, along with ten popular third-party plugins. The [compatibility guide](docs/COMPATIBILITY.md) lists every known difference from Windows.
- **Native and light.** No web views. Each widget is a lightweight desktop panel that sits on the desktop level, with normal windows or always on top, with click-through, edge snapping, fading, zoom and saved positions.
- **Mac styling, sensors and weather.** Liquid Glass on macOS 26 (a frosted blur on earlier systems), SF Symbols, Apple system fonts and colors that follow Light and Dark Mode; the Mac's temperatures, fan speeds, power draw and processor clocks; weather forecasts from MET Norway and offline sunrise, sunset and moon phase.
- **Skin Studio and Skin Packager.** Edit a skin with a live preview next to its code, and make `.rmskin` packages on the Mac.
- **Manage, layouts, updates and debugging.** Saved desktop layouts, favorites, a Debug window, Safe Start, and updates that are downloaded, verified and installed inside Deskset.
- **38 languages**, with corrections welcome on [Weblate](https://hosted.weblate.org/projects/deskset/).

### Changed and improved

- **A little less processor time.** The released app is built as a whole module again; the 0.5 and 0.6 releases were built file by file. In our measurements a skin update costs 8–18% less processor time.
- The build now checks that the app still runs on macOS 13, about 72,000 lines of code nothing used any more were removed, and twelve app self-test suites that had silently stopped running are back.

### Known limitations

- Windows-only plugins (DLLs) and Windows programs that a skin launches cannot run on the Mac. The skin still loads, and its Compatibility Notes list what is missing.
- Hardware sensor readings vary by Mac model and are close approximations, since Apple does not document them.
- Windows fonts are replaced by similar Mac fonts, so text can be a little wider or narrower.
- The translations have not been reviewed by native speakers yet, and the Skin Studio, compatibility notes and the Debug window are still in English. In Arabic and Hebrew, windows are laid out right to left only when the Mac's own language is right to left.
- Packages made with the Skin Packager have not been tried with Rainmeter on Windows yet.

### Upgrading

- Your skins, saved layouts and settings are preserved, and coming from 0.6.1 nothing behaves differently. Choose **Update** in the update notice or **Check for Updates…** in the Deskset menu, or download the disk image for your Mac. Still supports macOS 13 and later on Apple silicon and Intel Macs.

[Full changelog](https://github.com/jokyme/Deskset/compare/v0.6.1...v1.0.0)

## 0.6.1

This release makes the translations read naturally, adds the Skin Packager for making `.rmskin` packages, and lets clicks on a widget's empty areas reach what is below it again.

### Added

- **Skin Packager.** Make `.rmskin` packages on the Mac, following the steps of Rainmeter's Skin Packager: the package's name, author, version and header image, the skins, layouts and plugins it contains, and what the installer loads afterwards. Open it with the box icon next to "Create new skin" above the skin list in Manage. Packages use the format Rainmeter's installer reads on Windows.
- **Translate on Weblate.** Anyone can now improve Deskset in their language in the browser on [Weblate](https://hosted.weblate.org/projects/deskset/), no Git needed.

### Changed and improved

- **Rewritten translations.** All 38 languages were translated again, using each language's usual macOS terms and natural phrasing instead of word-for-word renderings of the English. Several English texts were reworded as well, such as the notice for a skin that hid itself.
- The Edit menu and the Edit buttons now use different words where a language needs them, for example "Édition" and "Modifier" in French.
- The skin list in Manage widens so the "Active skins" menu is no longer cut off in longer languages.

### Fixed

- Clicks on a skin's transparent areas reach the desktop icons and windows below it again. Since 0.2.0 the whole rectangle of a skin had caught every click.

### Known limitations

- The translations have not been reviewed by native speakers yet. Corrections are welcome on [Weblate](https://hosted.weblate.org/projects/deskset/).
- The skin editor (Skin Studio), compatibility notes and the Debug window are still in English.
- What a skin draws is not translated: skins keep their own text, and the Time measure keeps Rainmeter's English default.
- In Arabic and Hebrew the text is translated, but windows are laid out right to left only when the Mac's own language is right to left.
- Packages made with the Skin Packager have not been tried with Rainmeter on Windows yet.

### Upgrading

- Your skins, saved layouts and settings are preserved. Coming from 0.5.2? Deskset now shows the Mac's language if it has it (see 0.6.0); choose English in Settings › General › Language to keep the English interface. Still supports macOS 13 and later on Apple silicon and Intel Macs.

[Full changelog](https://github.com/jokyme/Deskset/compare/v0.6.0...v0.6.1)

## 0.6.0

This release speaks your language: Deskset's menus, windows and alerts are now available in 38 languages.

### Added

- **38 languages.** The menu bar menu, skin menus, Manage, Settings, About, the skin installer and the update, install and restart dialogs are translated into the same languages Rainmeter ships: Arabic, Bulgarian, Chinese (Simplified and Traditional), Croatian, Czech, Danish, Dutch, Estonian, Finnish, French, German, Greek, Hebrew, Hungarian, Indonesian, Italian, Japanese, Korean, Latvian, Lithuanian, Malay, Norwegian Bokmål, Polish, Portuguese (Brazil and Portugal), Romanian, Russian, Serbian (Cyrillic and Latin), Slovak, Slovenian, Spanish, Swedish, Thai, Turkish, Ukrainian and Vietnamese. Permission prompts are translated too.
- **Language setting.** Choose Deskset's language in Settings › General › Language, or follow the Mac. Deskset offers to restart to use the new language. System Settings › General › Language & Region › Applications sets the same choice.

### Known limitations

- The translations are first drafts. If you speak one of these languages, corrections are welcome — see [Translations](CONTRIBUTING.md#translations).
- The skin editor (Skin Studio), compatibility notes and the Debug window are still in English.
- What a skin draws is not translated: skins keep their own text, and the Time measure keeps Rainmeter's English default.
- In Arabic and Hebrew the text is translated, but windows are laid out right to left only when the Mac's own language is right to left.

### Upgrading

- Your skins, saved layouts and settings are preserved. Deskset now shows the Mac's language if it has it; choose English in Settings › General › Language to keep the English interface. Still supports macOS 13 and later on Apple silicon and Intel Macs.

[Full changelog](https://github.com/jokyme/Deskset/compare/v0.5.2...v0.6.0)

## 0.5.2

This release brings more of Rainmeter 5.0's mouse and tooltip options to the Mac, and makes click-through skins reachable again.

### Added

- **Tooltip styles.** `ToolTipIcon` shows an icon before the tooltip title (Info, Warning, Error, Question, Shield or an icon file), `ToolTipType=1` draws a balloon tooltip, and `ToolTipWidth` sets where the text wraps.
- **Every built-in cursor.** All `MouseActionCursorName` names now show a cursor, including HELP, BUSY, WAIT, PEN, UPARROW and the move and diagonal resize cursors. Custom `.cur` and `.ani` files in a skin's `@Resources\Cursors` folder work too; animated cursors show their first frame.
- **Reach click-through skins.** Hold ⌘ or Control over a click-through skin to drag it, open its menu with Control-click or select it with Control-Option-click.

### Changed and improved

- `Blur`, `BlurRegion` and the blur bangs now have no effect and no longer show a compatibility note, matching Rainmeter 5.0 on Windows 10 and later.
- Installing a skin package that requires a newer Rainmeter than 5.0 now shows a warning. The package can still be installed.

### Fixed

- Fixed a layout loop in the Manage window that could make Deskset quit while restoring the window's minimum size.

### Upgrading

- Your skins, saved layouts and settings are preserved. Still supports macOS 13 and later on Apple silicon and Intel Macs.

[Full changelog](https://github.com/jokyme/Deskset/compare/v0.5.1...v0.5.2)

## 0.5.1

This release fixes a crash after installing skin packages and several skin-engine compatibility issues.

### Fixed

- Fixed Deskset quitting unexpectedly after installing a skin package, or when the Manage window showed a skin folder after a skin with metadata.
- TextEdit `InitialText` now follows dynamic variables until first focus. `!TextEdit:Reset` restores that behavior until the next focus, while dismissing or submitting keeps edited text protected.
- Measure actions can now safely update their own measure: finite chains no longer crash or repeat change notifications, including when numbered conditions are removed during an update.
- Time measures now evaluate parenthesized `TimeStamp` formulas, including variable and measure references, when their options are read. Existing empty-timestamp behavior is unchanged.
- RunCommand `Close` now keeps collecting output until the program exits, without an early FinishAction or truncated OutputFile. `Timeout` retains its separate early-completion behavior.

### Upgrading

- Your skins, saved layouts and settings are preserved. Still supports macOS 13 and later on Apple silicon and Intel Macs.

[Full changelog](https://github.com/jokyme/Deskset/compare/v0.5.0...v0.5.1)

## 0.5.0

This release makes skins easier to manage and debug, improves text editing and graphics, and adds more Rainmeter 5.0 controls.

### Added

- **Favorites and automatic skin discovery.** Save shortcuts to individual skins and find newly copied skins and variants without refreshing the desktop.
- **A dedicated Debug window.** Inspect logs, live measures and variables, expression watches, displays, network interfaces and bundled plugin implementations. Refresh a selected skin when its files change.
- **More placement controls.** Choose a monitor, position skins from the right or bottom, use percentage coordinates and jump to an active skin from Manage.
- **A global drag lock.** Disable ordinary mouse dragging from General settings without changing each skin’s saved Draggable setting.
- **Safe Start and restart controls.** Recover a problematic startup by restoring the default desktop while keeping skin files and a backup of the previous layout. Restart Deskset from the menu or a skin command.
- **Persistent network statistics.** Cumulative network totals survive app restarts. Clear them from General settings or with `!ResetStats`.
- **New skins, templates and metadata.** Create folders, a root resources folder and UTF-16 skin files from Manage, save, edit and delete reusable templates, and add the standard five blank `[Metadata]` fields to skins that have no metadata section.

### Changed and improved

- **More complete skin menus.** Open a skin’s folder from its config name, load another skin from the same root, open the manual from Help, and choose the almost-transparent ~100% preset.
- **Zoom and multiple-skin selection.** Adjust skin zoom from Manage or the skin menu, set a global default or force it for all skins, and select skins together for shared movement, resizing and settings.
- **More complete text editing.** TextEdit meters support clipboard operations, undo, cursor navigation, selections and scrolling, with appropriate restrictions for read-only and password fields.
- **Broader graphics support.** SVG meters support gradients, reusable definitions, clipping and embedded images. Histogram images support rotation and color matrices. See the [compatibility guide](docs/COMPATIBILITY.md) for remaining differences.
- **Clearer installer choices.** Choose whether to load an included skin or layout and whether to back up replaced skins. Modern merge packages preserve unrelated files without creating an extra skin backup.
- **More Rainmeter command support.** Added target-first skin commands, compound group selectors, media-key commands and dynamic anchor changes.
- **Persistent logging and clearer version details.** File logging remembers its enabled state across restarts. About shows and copies version, build, architecture and path details, while Debug identifies plugin implementations bundled with Deskset.

### Fixed

- Fixed native skin backgrounds, drawing and pointer input becoming misaligned after zooming.
- File drops now honor deletion confirmation and replacement settings, with rollback handling for failed replacements.
- `!ActivateConfig` targeting the variant already running now brings it forward without reloading it or resetting its measures.

### Upgrading

- Your skins, saved layouts and settings are preserved. Save open edits before updating or replacing the application.
- Still supports macOS 13 and later on Apple silicon and Intel Macs. Windows-only plugins and programs cannot run directly on macOS.

[Full changelog](https://github.com/jokyme/Deskset/compare/v0.3.0...v0.5.0)

## 0.3.0

This release adds saved desktop layouts, updates you can download and install inside Deskset, and a clearer installation experience.

### Added

- **Saved desktop layouts.** Save, load, edit and delete layouts from Manage, or load one from the menu bar. Save an empty layout, exclude unloaded skins, or include your wallpaper. Loading a normal layout saves the previous configuration as `@Backup`.
- **Layout commands and package support.** Load layouts with `!LoadLayout`, open the Layouts tab with `!Manage Layouts`, or apply a layout included in a skin package during installation.
- **Updates inside Deskset.** Check from the menu or General settings, with automatic daily checks enabled by default. Choose **Update** to download and verify the correct version for your Mac, then **Install and Relaunch** when ready. Deskset prompts you to save open edits before restarting. Choose **Later** to postpone installation or **Skip This Version** to stop automatic reminders for that release.

### Changed and improved

- **Clearer native dialogs.** Update and installation windows now show progress, version details and readable error messages, with light and dark appearances and keyboard-accessible controls.
- **A styled disk image and guided installation.** The disk image includes a custom background, a drag-to-Applications arrow, and English and Chinese instructions. Open Deskset from the disk image to install or replace it; the installer verifies the copied app, prevents downgrades and keeps the previous copy available for recovery if replacement fails.
- **More complete layout restoration.** Layouts retain skin settings, saved positions and anchors, and support Rainmeter 5.0 `Zoom` values from 10–500%. Layout replacement waits for skin close actions before loading the new desktop.

### Fixed

- Fixed the disk-image installer remaining on its progress window after copying the application, preventing the installed copy from opening.
- Fixed player controls and audio spectrum recovery after quitting and reopening Music.

### Upgrading

- To upgrade from 0.2.0 or 0.2.1, download this release's DMG or ZIP and replace the application. In-app installation is available after upgrading.
- Your skins, saved layouts and settings are preserved. Save open edits and quit Deskset before replacing it manually.

[Full changelog](https://github.com/jokyme/Deskset/compare/v0.2.0...v0.3.0)

## 0.2.1

This release adds update checks, a clearer installation experience, and fixes for music widgets after Music restarts.

### Added

- **Update checks and notifications.** Check for updates from the Deskset menu or General settings. Deskset checks daily by default and automatically prompts once for each newer version; automatic checks can be turned off. **View Update** opens the GitHub release page to download the version for your Mac. Updates are not downloaded or installed automatically.

### Changed and improved

- **A styled disk image.** The installer now has a custom background, a drag-to-Applications arrow, and English and Chinese installation instructions.
- **Guided installation and replacement.** Open Deskset from the disk image to install it or replace an existing copy. The installer verifies the copied app's signature, prevents downgrades, asks you to quit running copies, and keeps the previous application available for recovery if replacement fails.

### Fixed

- Fixed player controls and audio spectrum recovery after quitting and reopening Music.

### Upgrading

- Quit Deskset and save any edits before replacing the application. Your skins, settings and desktop layout are preserved.
- Still supports macOS 13 and later on Apple silicon and Intel Macs.

[Full changelog](https://github.com/jokyme/Deskset/compare/v0.2.0...v0.2.1)

## 0.2.0

This release brings a new collection of desktop widgets, a simpler code-and-preview layout, and support for more Rainmeter skins.

### Added

- **The new Stationery widget collection.** Arrange your desktop with clocks, calendars, weather, system monitors, music controls, audio visualizers, photos, to-do lists, timers, launchers and more. Choose light or dark looks and English or Chinese labels, with multiple sizes for many widgets.
- **Weather and sun times.** See forecasts for a city, your Mac's time zone or your current location, along with sunrise, sunset and moon phases. Using your current location requires location permission.
- **More Mac hardware readings.** See temperatures, fan speeds, power use and more on your desktop. Available readings vary by Mac model and are approximate.
- **More macOS styling options.** Widgets can use system icons, fonts and colors that follow light and dark mode, plus Liquid Glass on macOS 26. Earlier systems use a frosted blur effect.

### Changed and improved

- **A simpler Skin Studio.** Code and live preview now sit side by side, making it easier to check changes as you edit. The previous visual editing interface, including canvas dragging, the layer list, component library and property inspector, has been removed. The editor interface is currently in English.
- **Broader Rainmeter compatibility.** Added support for more Rainmeter 5.0 features, including vector graphics, text input and file drag and drop. Some features still differ; see the [compatibility guide](docs/COMPATIBILITY.md).
- **Clearer permission messages.** Music and audio widgets distinguish missing access from an idle player, making it easier to understand why no data appears.

### Fixed

- Improved text encoding detection for older skins, reducing garbled Chinese and other text.
- Fixed the Turntable widget keeping an old title, artist or cover after the track changes.
- Improved audio visualizer recovery when sound returns. The spectrum strip stays visible while quiet unless Hide When Idle is enabled.
- Fixed stability issues when unloading and closing skins.

### Upgrading

- Still supports macOS 13 and later on Apple silicon and Intel Macs.
- Stationery is the new default widget collection. Upgrading from 0.1.0 preserves the original Deskset example skins and your desktop layout. Load the new widgets from Manage Skins.
- Windows-only plugins and programs still cannot run directly on macOS.

[Full changelog](https://github.com/jokyme/Deskset/compare/v0.1.0...v0.2.0)
