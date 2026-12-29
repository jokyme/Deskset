# Engine: skins, meters, measures and drawing (Mac vs Windows)

Scope: the skin runtime in `Sources/DesksetCore/Engine` (update cycle, layout, options, built-in measures and
meters, bangs the engine performs) and the drawing code in `Sources/Deskset` (`SkinRenderer`, `Renderers/*`,
`Fonts`, `Images`). Lua, plugins, audio, WebParser and the installer have their own files.

Everything here comes from the public manual (https://docs.rainmeter.net/manual/, the tips pages and the version
history) and from observing real skins and their authors' screenshots — never from Rainmeter's source code.
"Evidence" names the skins of the local compatibility corpus that show the behaviour (third-party skins, tested
locally only, not distributed).

Contents: 1. Layout and window size · 2. Text and fonts · 3. Options, skin language and compatibility notes ·
4. Measures · 5. Meters and drawing · 6. Mouse, bangs and actions · 7. Limits · 8. Known differences not fixed ·
9. Deskset extensions.

---

## 1. Layout and window size

### Coordinates and units
- Windows (Rainmeter): X, Y, W, H and font sizes are in screen pixels at 96 DPI (/manual/meters/general-options/).
- Mac (Deskset): one skin pixel is one macOS point. On a Retina screen everything is drawn at 2× (sharper, same
  layout). `#SCREENAREAWIDTH#`, `#WORKAREA…#` and SysInfo screen values are in points too.
- Why: macOS lays windows out in points; mapping pixels to points keeps a skin the same physical size it has on a
  typical Windows desktop.
- Skin impact: layouts match; bitmaps are shown at their pixel size in points (1 px image pixel per point), so
  low-resolution images look as soft as on a 100 % Windows display.
- Status: emulated

### A skin whose size is not a whole number of pixels
- Windows (Rainmeter): X, Y, W and H are pixels (/manual/meters/general-options/) and a skin window is a whole number
  of pixels; what the skin draws is shown pixel for pixel.
- Mac (Deskset): meter sizes and positions can be fractions of a point (`W=(100/3)`, a meter at a half-pixel
  position), and so can the skin's size. The skin is drawn into whole pixels from the window's top-left corner and
  shown pixel for pixel; the window itself is a whole number of points (macOS rounds window frames), so the last
  fraction of a point to the right and below stays transparent. Until 2026-09-28 the picture was stretched over the
  skin's exact size instead, by less than a pixel across its whole width or height, which resampled it: the
  pixel-exact lines of `TestSkins/Graphs/Aliased` (a half point wide at 1×) came out soft.
- Why: the skin's frames are shown in a layer of their own that always has the frame's size (docs/skin-threading.md
  §7.3); the stretching came from the view's layer having the skin's exact, fractional size.
- Skin impact: skins whose size is not a whole number of pixels (a half point at 1×, a quarter point at 2×, or any
  size a formula makes fractional) look sharper at their edges and in one-pixel lines; nothing moves.
- Status: identical (a difference from earlier Deskset builds, not from Windows)

### Relative positions (`r` / `R`) after aligned String and Bitmap meters
- Windows (Rainmeter): "If the value is appended with r, the position is relative to the top/left edge of the
  previous meter … R … relative to the bottom/right edge" (/manual/meters/general-options/). StringAlign "is
  always based on the value of X or Y" (/manual/meters/string/). Observed: the following meter is relative to the
  aligned meter's X / Y option (its anchor), and `R` adds W / H to the anchor, not to the moved box.
  Evidence: eClock (a "long shadow" of 20+ right-aligned copies at `X=1r Y=1r`; its Preview.png shows each copy one
  pixel right of and below the previous one), EasyInfo (the LED time at `X=0r Y=0r` over a centered "88:88:88"
  backlight overlaps it exactly), Enigma Sidebar System (a right-aligned label, its value at `X=9r`), FluentDash11
  Settings (rows placed with `Y=17R` after a `StringAlign=CenterCenter` caption are 64 px apart in the author's
  screenshot = caption anchor + H + 17; the moved box would give 50 px).
- Mac (Deskset): the same. `[Meter:X]` / `[Meter:Y]` still report the moved ("real") box, as the Section Variables
  page says ("may be different than the values in the meter options if StringAlign is used"). The same rule applies
  to Bitmap meters with `BitmapAlign` (judgment: the manual describes BitmapAlign like StringAlign). A hidden meter
  has no size and is never moved, so its anchor is its position.
- Why: the manual's anchor rule plus the authors' screenshots; the manual does not spell out r / R for aligned meters.
- Skin impact: right- / center-aligned stacks, shadows and label / value rows line up as on Windows.
- Status: identical (fixed in this round; earlier builds used the moved box, which scattered eClock's shadow and
  shifted every right/center-aligned stack)

### When the window size is computed
- Windows (Rainmeter): "DynamicWindowSize: If set to 1, the window size is adjusted on each update to fit the
  meters"; otherwise it is fixed when the skin loads; `!MoveMeter` re-evaluates it.
- Mac (Deskset): without DynamicWindowSize the size is computed once, at the end of the first update, from every
  visible meter (content meters of a Container do not count) and the `BackgroundMode=0` image. A `!Redraw` /
  `!UpdateMeter` run by an IfCondition / IfAboveAction… while the first update's measures are still updating no
  longer sizes the window early (it used to size it from meters that had not been updated — all String meters
  empty — and the skin stayed cut off; evidence: EasyInfo, whose blinking clock runs `[!Redraw]` from a Calc
  measure). SkinWidth / SkinHeight override the computed size.
- Why: as documented; the early sizing was an engine bug.
- Skin impact: skins whose text grows after load still need DynamicWindowSize or a fixed W, as on Windows.
- Status: identical (the early-sizing bug is fixed in this round)

### Meter geometry before the first update
- Windows (Rainmeter): not documented. The inline Lua page says the main chunk runs "during the initialization phase
  of the skin" and Initialize() "during the first update cycle"; measures update before meters in every update, and
  the Lua manual describes `Meter:GetX()` / `GetW()` as the meter's (real) position and size.
- Mac (Deskset): meters are laid out at the end of the first update's meter pass. Anything that asks for a meter's
  position or size before that — a script's main chunk (it runs while the skin loads), its Initialize() and first
  Update() (`Meter:GetX/GetY/GetW/GetH`, `SetX…` too), `[Meter:X]` / `[Meter:W]` section variables read by
  measures in the first update, by DynamicVariables options while the skin loads, or by a meter in the first
  update's meter pass that names a meter below it (not placed yet in that pass) — first triggers a provisional
  layout from the meters' options: X / Y with `r` / `R`, W / H, Padding, Hidden, Container, image and shape sizes,
  and for String meters the text of Text / Prefix / Postfix with the bound measures' values at that moment (at load
  the initial 0 / "", so a meter bound to a measure shows "0"). The provisional layout never sets the window size:
  without DynamicWindowSize the size is still computed once, at the end of the first update, from the updated meters
  (see above). The first update's own layout replaces every provisional frame. Fixture:
  `TestSkins/Engine/Compat/EarlyGeometry.ini` (its Initialize() reported "title 0x0, badge at x=0" before).
- Why: before this, every frame was 0 until the end of the first update, so scripts that store a meter's position
  or size in Initialize() (animation start points, Enigma's taskbar width script reading `GetW()` in its first
  Update()) and measures computing from `[Meter:X]` in the first update got 0. Judgment call: the manual does not say
  when meter geometry exists; options are known at load, so a layout from them is the closest meaningful value.
- Skin impact: geometry read early matches the options (and static texts); values that depend on measures (String
  meters bound to them) are only right after the first update, as for any first-update reader.
- Status: emulated (judgment call)

### Background image size (`BackgroundMode=0`)
- Windows (Rainmeter): "All general image options are valid for Background"; mode 0 shows the image at its size.
- Mac (Deskset): the window is at least as large as the image after ImageCrop / ImageRotate (and EXIF orientation
  with UseExifOrientation=1) — the size that is drawn. The options are read once when the skin loads.
- Judgment: a skin that sets `Background=` without `BackgroundMode` gets mode 0 (the manual's default is 1,
  transparent, which would make the Background option do nothing).
- Why: the window must hold what is drawn.
- Skin impact: none.
- Status: identical (+ one judgment call)

### Container
- Windows (Rainmeter): content is clipped/masked by the container; containers cannot be nested.
- Mac (Deskset): the same; `[ContentMeter:X]` is in skin coordinates (judgment: the manual is silent). An invalid
  `Container=` (missing meter, itself, nested) is a log line, not a compatibility note — Rainmeter rejects it too.
- Why: as documented.
- Skin impact: none.
- Status: identical

### Window levels (`AlwaysOnTop`)
- Windows (Rainmeter): -2 On Desktop, -1 Bottom, 0 Normal (default), 1 Topmost, 2 Stay Topmost.
- Mac (Deskset): -2 = just above the Finder's desktop icons; -1 = below normal windows, hidden by Show Desktop /
  Mission Control ("will not stay visible when showing the desktop"); 0 = normal level; 1 = floating level (also
  over full-screen apps); 2 = above the Dock, below the menu bar. New skins start On Desktop (-2).
- Why: macOS has no "desktop" window a skin can be pinned to; these levels are the closest equivalents. The -2
  default is a product choice (widgets on a Mac are expected to sit on the desktop).
- Skin impact: `DefaultAlwaysOnTop` / the skin's own setting still apply once chosen.
- Status: emulated

---

## 2. Text and fonts

### Font size
- Windows (Rainmeter): `FontSize` is in points at 96 DPI.
- Mac (Deskset): pixels = FontSize × 96 / 72 (FontSize=10 → 13.33 points of text), so text takes the same room as
  on Windows at 100 % scaling.
- Why: macOS points are 72 per inch; Rainmeter's sizes assume 96 DPI.
- Skin impact: none (sizes match Windows at 100 % scaling).
- Status: emulated

### Font substitution
- Windows (Rainmeter): FontFace names an installed family; Arial when it is missing ("Arial is now the default font
  when FontFace is not specified or errors occur").
- Mac (Deskset): installed / registered family first; then a table of Windows fonts that macOS does not ship (Segoe UI
  and its weights → the system font with Segoe UI's line metrics 2210/514/0 per 2048, so `Y=0R` stacks keep their
  spacing; Calibri → system font; Consolas / Lucida Console → Menlo; Cambria / Constantia → Georgia; Tahoma →
  Verdana; Century Gothic → Futura; Bahnschrift → DIN Alternate; Microsoft YaHei → PingFang SC; Meiryo / Yu Gothic →
  Hiragino Sans; Malgun Gothic → Apple SD Gothic Neo; …); then full / PostScript names ("Fira Sans Bold") and names
  with trailing style words ("Roboto Light Italic" → Roboto 300 italic); finally Arial. Marlett's window-control
  letters (0 1 2 r 3 4 5 6 a) map to Unicode symbols. Segoe MDL2 Assets / Segoe Fluent Icons private-use glyphs
  have no Mac equivalent (fallback font, usually empty boxes).
- Why: those fonts are Microsoft's and are not on a Mac. Only Segoe UI's vertical metrics are copied; the other
  substitutes keep the Mac font's own line height.
- Skin impact: text is a little wider or narrower than on Windows; fixed-width clipping (`ClipString`) may cut at a
  different character. Icon fonts from Windows show nothing.
- Status: emulated / partial (icon fonts: not supported)

### System font designs (`FontFace=System Rounded`, `SF Mono`, `New York`…)
- Windows (Rainmeter): FontFace names an installed family. `System` is an old Windows bitmap font; the Apple names
  below are not installed on Windows (Arial is used).
- Mac (Deskset): after the installed and skin-registered families (which still win: a user who installed Apple's SF
  Pro Rounded or SF Mono family gets it), these names draw the designs of the Mac system font — `System` (the system
  font; `System Font`, `SF Pro`, `-apple-system` already did), `System Rounded` / `SF Pro Rounded` / `SF Rounded` /
  `ui-rounded` (rounded), `System Mono` / `System Monospaced` / `SF Mono` / `ui-monospace` (monospaced) and
  `System Serif` / `New York` / `ui-serif` (New York). FontWeight, StringStyle, trailing style words ("System Rounded
  Semibold"), inline `Face`, `Weight` and `Italic` work as for any family: italic keeps the weight (every weight,
  Medium included); the rounded design has no italic and is slanted. `Stretch` applies to the standard design only;
  the system font has no condensed or expanded italics, so stretched italic text is the stretched face at its weight,
  slanted. The editor's font menu offers System Rounded, System Mono and System Serif after System Font. (Italic
  system text now keeps its weight and width in every design; before, bold italic Segoe UI substitutes drew as regular
  italic, and stretched italic text as regular-width italic.)
- Why: Deskset extension — the designs are part of macOS but have no installable family name, so skins could not ask
  for them. `System` meaning the system font follows what Mac skin authors expect; Windows skins hardly use the old
  bitmap font.
- Skin impact: none for Windows skins (except `FontFace=System`, drawn in the Mac system font rather than Arial). Mac
  skins can use the rounded, monospaced and serif system fonts; on Windows the same skin falls back to Arial.
- Status: Deskset extension

### Skin fonts (`@Resources\Fonts`, `LocalFont`)
- Windows (Rainmeter): TrueType / OpenType fonts in the root config's `@Resources\Fonts` "are automatically
  loaded and can be used with the FontFace option"; `LocalFontN=` loads more. Fonts elsewhere in a package (e.g.
  eClock's MazzardH-Bold.ttf at the package root) must be installed by the user.
- Mac (Deskset): the same files are registered for the process before the skin measures any text. On every skin
  load / refresh the folder is read again: fonts added or replaced since are registered (a replaced file is
  registered again), removed ones are unregistered, and skins already on screen are measured again
  (`Skin.fontsDidChange()`: their window size is recomputed once, even without DynamicWindowSize, because the
  first size was measured with a fallback font — this cannot happen in Rainmeter, which loads the fonts first).
- Why: macOS registers fonts per process; a skin's fonts may appear after other skins were laid out.
- Skin impact: fonts added to @Resources\Fonts are picked up by "Refresh skin".
- Status: identical (Mac-only re-measuring when fonts appear later)

### Clipped text in "cpu meter" (investigated)
- Windows (Rainmeter): the window size is fixed when the skin loads unless DynamicWindowSize=1; the CPU measure page
  does not say what the first reading is.
- Observed: "cpu meter" (Rallifornia from @Resources\Fonts, `Text=CPU: %1%.`, CharacterSpacing 1|1, no
  DynamicWindowSize) drew its text past the right edge of the window.
- Root cause: not the font. The measured width equals CoreText's advance width of the text plus the inline
  CharacterSpacing (173.3 + 8 × 2 = 189.3 → 190 px), the script glyphs stay inside their advances, and the font is
  registered before the first measurement. The window width is fixed at the first update, and the first CPU
  reading on the Mac is 0 ("CPU: 0%." is a digit narrower than "CPU: 11%."), so later values are cut off.
- Mac (Deskset): window sizing follows Rainmeter (see §1). The app's first CPU sample is now the average load since
  boot (see CPU in §4), so the first value — and the width fixed from it — is realistic.
- Skin impact: skins whose only text grows after load and that lack DynamicWindowSize / a fixed W can still be cut
  off when a later value is longer; the same happens in Rainmeter whenever the first value is shorter.
- Why: the Mac data source needs two samples for a percentage over an interval; the first one has none.
- Status: identical (fixed by the first-sample change)

### AccurateText
- Windows (Rainmeter): `AccurateText=0` (default) measures text GDI+-style with extra padding; 1 uses Direct2D-like
  metrics.
- Mac (Deskset): 0 adds 1/6 em of horizontal padding on each side (the commonly cited GDI+ value) and insets the
  text by it; 1 uses the CoreText advance width. Line height = ascent + descent + line gap of the tallest run.
  Trailing whitespace is not counted (DirectWrite behaviour) unless `TrailingSpaces=1` at the end of a paragraph.
  Widths / heights are rounded up to whole pixels.
- Why: the exact GDI+ padding is not documented.
- Skin impact: String meters may be a pixel or two wider or narrower than on Windows.
- Status: emulated

### Empty String meters
- Windows (Rainmeter): version history 3.0: "Fixed an issue with Direct2D where a string meter with an empty string
  would still have a width and height" — an empty string has no size.
- Mac (Deskset): an empty text has no size — except when it is empty only because a bound measure has no data on the
  Mac (a Windows plugin DLL no module provides, such as HWiNFO, a registry value that is not emulated, a SysInfoType
  without a Mac answer, a MacSensors sensor without a reading; `Measure.valueUnavailable`):
  then the meter keeps the height of one line of its font (width 0), because on Windows the value would be there.
  Evidence: FluentDash11 CPU / GPU panels, where rows stacked with `Y=5R` below a value from MSI Afterburner and
  CoreTemp (before Deskset provided them) collapsed onto each other. Measures of other modules keep the
  Rainmeter rule unless they report `valueUnavailable`.
- Judgment: the round's brief said DirectWrite measures an empty layout as one line; the manual's history entry says
  Rainmeter gives an empty string no size, so that rule is kept for real empty strings.
- Why: on the Mac many values are empty only because a Windows plugin or registry value has no counterpart; letting
  those rows collapse would break layouts that are fine on Windows.
- Skin impact: rows below a missing value keep their spacing; genuinely empty strings behave as in Rainmeter.
- Status: identical (+ Mac-only emulation for unavailable data)

### Anti-aliasing, Angle, clipping and tabs
- Windows (Rainmeter): `AntiAlias=1` smooths text; `Angle` rotates without changing size/position; ClipString
  1/2; tab stops not documented.
- Mac (Deskset): `AntiAlias=0` draws aliased (jagged) text, as the manual says — harsher than users expect on a Mac.
  Angle rotates around the StringAlign anchor, clockwise for positive radians; the SolidColor background is not
  rotated. ClipString=1 wraps only when both W and H are set, otherwise every line gets "…"; ClipString=2 also puts
  "…" on the last visible line when lines are cut by height; a single long word is clipped without "…". Tab stops
  every 4 × the font size (DirectWrite's default). A trailing newline adds no empty line.
- Why: judgment calls where the manual is silent (Angle's centre: the linked forum post is not part of the manual).
- Skin impact: skins without AntiAlias=1 look jagged, as the option asks.
- Status: emulated (judgment calls where the manual is silent)

### Inline options
- Windows (Rainmeter): InlineSetting / InlinePattern (/manual/meters/string/inline/), drawn by DirectWrite.
- Mac (Deskset): every documented InlineSetting is drawn with CoreText. Judgments where the manual is silent:
  CharacterSpacing's leading space before the first character of a line is kept as an indent; a later span of the
  same kind wins where two overlap; GradientColor with "alternative gamma" interpolates in linear light; each match
  of a gradient pattern gets its own gradient box; inline Shadow is clipped to the meter ("the shadow drawing surface
  [is] the size of the meter itself").
- Why: CoreText and DirectWrite shape and space text differently in details.
- Skin impact: small spacing differences; Typography features depend on the Mac font having them.
- Status: emulated

---

## 3. Options, skin language and compatibility notes

### Section variables in options without DynamicVariables
- Windows (Rainmeter): "Section variables are always dynamic. DynamicVariables=1 will always be needed on a measure or
  meter section where the variable is used in an option value" (/manual/variables/section-variables/); the Dynamic
  Cheat Sheet adds that `!SetOption` makes its target "dynamic for one update". The manual does not say what a
  non-dynamic option does with `[Name]`. Observed: skins known to work resolve it once, when the options are read,
  and then keep that value. Evidence: HDD_Usage_Bars (`[MeterIconHover] X=[MeterDiskIcon:X]`, a hidden ring without
  DynamicVariables; the next icon at `X=134r` is 134 px right of the first icon in the author's screenshot, so the
  ring's X was the icon's 1, not 0 — and the three-drive variant would stack two icons otherwise), Mini Weather
  (`X=([Icon:X] + [Icon:W] / 2)` centers the temperature under the icon), HMNmeter2 (mouse regions at
  `X=([Button:X] * #Scale#)`).
- Mac (Deskset): section variables are resolved in every read of a section's options after the skin loaded, and kept
  until the next read: a section without DynamicVariables whose options name a measure or meter (`[Name]`,
  `[Name:X]`, `[&Name]`) reads them once more when the first update reaches it — after the measures were updated
  and the meters above it were placed — and again after a `!SetOption` on it. This includes `MeterStyle`
  (`MeterStyle=StyleButton[MeasureState]`). `[Name]` that names no section stays as written; escapes (`[*Name*]`)
  and character references work as before. A measure reading `[Meter:X]` in the first update (measures update
  before meters) gets the provisional layout of §1 ("Meter geometry before the first update"), not 0; so does a
  meter that names a meter below it (`X=([Target:X] - 4)` above `[Target]`), which is not placed yet when the first
  update reaches the reader.
- Log lines: a value that cannot be checked before its section variables have values is not reported at load — a
  MeterStyle name built from one (Enigma's Reader / Notes grabbers `StyleReaderGrabber[MeasureActive1]`, whose
  DynamicVariables=1 comes from a style; its Launchers' and Dock menu's `…Icon[MeasureProcess]`, which read "0" at
  load and "Running" / "Closed" once the Process measure has updated), a Calc `Formula` or an `IfCondition` that
  names a meter. They are checked at the first update, with the values resolved, and reported then if still wrong.
  Earlier builds logged spurious "MeterStyle … does not exist" warnings for them (8 per Reader / Notes skin).
- Judgment: Rainmeter presumably resolves them when the skin loads, before any measure has a value; the Mac resolves
  them at the first update, so a measure value is its first value (Simple Clean Greets shows "Good afternoon,
  <user>!" for `Postfix=,[MeasureUserName]!` with an `UpdateDivider=-1` SysInfo measure), not an empty string.
  Meter positions and sizes are the same either way for meters above the section. The value is never updated
  without DynamicVariables=1 (a `[MeasureCPU]` in a static Text stays at its first value).
- Why: the corpus evidence above; the load-time read has no measure values and no meter positions yet.
- Skin impact: layouts that place meters with `[Meter:X]` / `[Meter:W]` without DynamicVariables line up as on
  Windows; values meant to change still need DynamicVariables=1, as in Rainmeter.
- Status: emulated (resolution time: judgment call)

### Misspelled / legacy option names
- Windows (Rainmeter): not documented; skins known to work use `ValueReminder` for `ValueRemainder` on Roundline /
  Rotator (Enigma's Sidebar / Taskbar / World clocks, 21 uses; Elegant Watch) and their hands move.
- Mac (Deskset): `ValueReminder` is accepted wherever `ValueRemainder` is read (MeterStyles and `!SetOption` too);
  the documented spelling wins when both are set. The Image meter's deprecated `Path` (for ImagePath) works too.
- Why: other misspellings found in the corpus are not aliased because nothing shows that Rainmeter
  accepts them: `GrayScale` (one Enigma style; the manual spells Greyscale), `Substitue` (Nelamint Player).
- Skin impact: analog clocks written with the misspelling move their hands.
- Status: identical (by observation)

### Compatibility notes shown to users
- Windows (Rainmeter): errors and warnings go to the log (About → Log).
- Mac (Deskset): `skin.issues` ("Compatibility Notes" in the menu and Manage window) lists only things that work
  differently on the Mac: Windows-only measures and plugins (Windows DLLs no module provides), unsupported bangs,
  registry values that do not exist here, SysInfo types without a Mac answer,
  WebParser certificate flags. Mistakes in the skin that Rainmeter treats the same way are log lines only: a missing
  MeterStyle, an invalid Container, an unknown bang (not in the manual), a `Measure=` / `Meter=` type that does not
  exist, `Measure=Plugin` without `Plugin=`, a `SysInfoType` the manual does not list. Values that depend on
  section variables are checked only once those resolve (see "Section variables in options without
  DynamicVariables").
- Core-only contexts: plugins the Deskset app implements (NowPlaying, MediaKey, WiFiStatus, AudioLevel, Win7Audio,
  AppVolume, InputText, FrostedGlass, iTunes, WebNowPlaying, Chameleon, IsFullScreen, GetActiveTitle, SysColor) are
  registered by the app at startup, so users never see a note for them. Where DesksetCore runs without the app (the
  self-tests, tools), the note says `Plugin "NowPlaying" is provided by the Deskset app and is not available here`
  instead of calling them Windows plugins (`Skin.appProvidedMeasures`); the app registers those built-in 5.0 measures
  (`NowPlaying`, `MediaKey`, `WiFiStatus`, `Audio`, `AudioLevel`, `InputText`, `iTunes`) for both `Measure=` and
  `Plugin=`. The app self-test checks that `Skin.appProvidedMeasures` is exactly the set of names the app registers.
- Transient notes: `Skin.removeIssue(_:)` takes a note back when it no longer applies (the app uses it for macOS
  permissions granted after the note was added, and RecycleManager for the Trash size once it can be read); a note
  removed and added again moves to the end of the list.
- Why: the notes tell users what to expect on a Mac; a skin's own mistakes are not a Mac difference.
- Skin impact: fewer, more relevant notes; authoring warnings are still in the log.
- Status: Mac-only UI

### Hex colors with a `0x` prefix
- Windows (Rainmeter): the manual (Option Types → Color, https://docs.rainmeter.net/manual/skins/option-types/#Color)
  only documents `RRGGBB[AA]` and `R,G,B[,A]`; how a `0x` prefix is read is not documented.
- Mac (Deskset): `0xRRGGBB` / `0xRRGGBBAA` (`0x` or `0X`) are accepted as hex colors. Evidence: EasyInfo writes every
  color as `0x0F0F2F` (before this, its background was the default gray and its text black on the Mac).
- Why: judgment call — skins in the wild write colors this way and evidently saw them work; C-style hex parsing
  accepts the prefix.
- Skin impact: such skins show their intended colors instead of the defaults.
- Status: emulated (judgment call; earlier builds rejected the prefix)

### Skin files (`.ini` / `.inc`, `@Include`)
- Windows (Rainmeter): section and key names are case-insensitive, `;` starts a comment line, "Rainmeter will ignore
  quotes around option values", a repeated section is "entirely ignored", `@Include` merges a file as if pasted, and
  relative paths are "relative to the current skin folder" (/manual/skins/, /manual/skins/include-files/).
- Mac (Deskset): the same. Judgment calls where the manual is silent: one pair of matching quotes, `"` or `'`, around a
  whole value is removed (`"""x"""` → `""x""`); a key repeated within one section of one file: the first wins; an
  `@Include` before any section is ignored (with a warning); a missing include file is also looked for next to the
  including file and case-insensitively; encodings: UTF-32 / UTF-8 / UTF-16 byte-order marks, BOM-less UTF-16, UTF-8,
  otherwise the ANSI code page of the Mac's language (next entry); an unterminated `[Name` line is a section header;
  include limits 30 levels, 500 files, 32 MB per file. `!WriteKeyValue` preserves line breaks as `#CRLF#` and writes a
  value with leading or trailing spaces in quotes (so it reads back unchanged).
- Why: the manual does not describe these edge cases; the fallbacks only apply when a file would otherwise be missing.
- Skin impact: none for valid skins.
- Status: identical (+ leniencies)

### Legacy ANSI skin files (code page)
- Windows (Rainmeter): the extended characters of a file saved as ANSI are "based on the Windows Codepage (locale)
  active in your Windows system": Windows-1252 in the US and Western Europe, GBK (936) on a Simplified Chinese
  Windows, Big5 (950) on a Traditional Chinese one, and so on. UTF-16 LE is the encoding that reads the same everywhere
  (/tips/unicode-in-rainmeter/).
- Mac (Deskset): macOS has no system code page, so the first language in System Settings > General > Language & Region
  stands for the Windows locale: Simplified Chinese → 936 (GBK), Traditional Chinese → 950 (Big5), Japanese → 932,
  Korean → 949, Thai → 874, Vietnamese → 1258, Russian and other Cyrillic languages → 1251, Central European
  languages → 1250, Greek → 1253, Turkish → 1254, Hebrew → 1255, Arabic and Persian → 1256, Baltic languages → 1257,
  any other language → 1252. The app picks it when it starts, before any skin loads, and uses it for skin and include
  files, Lua scripts, QuotePlugin files, WebParser's CodePage=0 fallback, the Skin Studio and the installer. A file
  written back (`!WriteKeyValue`, the Skin Studio, variables kept on reinstall) stays in that code page; text the code
  page cannot hold switches the file to UTF-16 LE with BOM (the Skin Studio's code view asks first). Byte-order marks,
  BOM-less UTF-16 and valid UTF-8 are detected first, whatever the language, and a file that is not valid in the code
  page is read as Windows-1252 (nothing is dropped). The command-line modes do the same (`--render` follows
  `-AppleLanguages`, or `--languages`; with `--clock` it reads in 1252 unless `--languages` says otherwise);
  `--self-test` keeps 1252 on every Mac. RunCommand's `OutputType=ANSI` and Lua strings that are
  not UTF-8 stay Windows-1252 (see their entries). Deskset 0.1.0 read every ANSI file as Windows-1252.
- Why: the Mac's language is the closest equivalent of the Windows locale. Judgment call: only the first language
  counts, like the one system locale on Windows.
- Skin impact: an ANSI skin in the code page of the user's language shows its text and font names correctly (a GBK
  skin with `FontFace=微软雅黑` draws in PingFang SC on a Mac set to Simplified Chinese). An ANSI skin in another code
  page shows wrong characters, as on a Windows set to another locale; saving it as UTF-16 LE (or UTF-8) makes it read
  the same on every Mac. A change of language applies the next time Deskset starts.
- Status: identical (judgment call: the Mac's first language stands for the Windows locale)

### Variables (details)
- Windows (Rainmeter): `#Var#`, nested `[#Var]`, escapes `#*Var*#` / `[*Name*]`, character variables `[\x263A]` /
  `[\9731]` for "x0–xFFFE / 0–65536"; `[M:]` gives "up to ten decimal places" (/manual/variables/); environment
  variables `[%Name]` (5.0+) and legacy `%Name%` (`SyntaxVersion=1`).
- Mac (Deskset): the same, plus: character variables accept any Unicode code point up to U+10FFFF (emoji) and an
  upper-case `X`; a variable's value is scanned again where it is used, so `!SetVariable V "[MeasureCPU]"` behaves as
  text substitution; `#Var#` is resolved before section variables (manual: normal variables take priority);
  `[M:%]` is clamped to 0–100, `[M:/N]` accepts any finite non-zero divisor, and numbers are rounded half away from
  zero (`[M:0]` of 2.5 = 3) with trailing zeros removed unless a decimal count is given; `[%Name]` and
  (`SyntaxVersion=1`) `%Name%` expand both macOS process environment variables and 20 common Windows environment
  variable names (`USERPROFILE`, `APPDATA`, `LOCALAPPDATA`, `PROGRAMDATA`, `PROGRAMFILES`, `TEMP`, `PUBLIC`,
  `WINDIR`, `SYSTEMDRIVE`, `USERNAME`, `COMPUTERNAME`, `NUMBER_OF_PROCESSORS`, `OS`, `PROCESSOR_ARCHITECTURE`, etc.)
  to macOS equivalents.
- Why: judgment calls where the manual is silent; macOS draws every Unicode plane; Windows skins reference Windows
  environment variables in file paths.
- Skin impact: none for valid skins.
- Status: identical (+ leniencies / emulated Windows env vars)

### Light and dark mode variables (`#MACAPPEARANCE#`, `#MACDARKMODE#`, `#MACACCENTCOLOR#`…)
- Windows (Rainmeter): no such built-in variables.
- Mac (Deskset): seven dynamic built-in variables describe the Mac's appearance: `#MACAPPEARANCE#` (`Dark` or `Light`,
  also in `@Include` paths: `@Include=#@#Theme-#MACAPPEARANCE#.inc`), `#MACDARKMODE#` (1 or 0), and as `R,G,B,A` colors
  resolved for the appearance `#MACACCENTCOLOR#` (System Settings → Appearance → Accent color), `#MACLABELCOLOR#`,
  `#MACSECONDARYLABELCOLOR#`, `#MACTERTIARYLABELCOLOR#` (text) and `#MACSEPARATORCOLOR#` (hairlines). Like every
  built-in they cannot be set by `[Variables]` or `!SetVariable` — in `@Include` paths too, so a fallback
  `MACAPPEARANCE=Light` never picks the theme file — and options see changes only with `DynamicVariables=1`. When macOS
  switches between light and dark or the accent color changes (or the clock, week or temperature setting of the next
  entry does), every skin that uses one of them or of those three — in its files, an `@Include` path, or read by an
  option, bang or script — runs `[Rainmeter] MacOnAppearanceChangeAction`, `[!Refresh]` when the option is not set
  (write `MacOnAppearanceChangeAction=` to turn it off); skins that use none are left alone by that implicit refresh,
  but an action a skin writes itself runs in any skin (one may follow the appearance through SysColor or a script). The
  action's own variables are resolved when it runs, so `#MACLABELCOLOR#` in it is the new color (other actions keep the
  `#Var#` values of when they were read), and `[Variables]` built from the appearance variables (`Fg=#MACLABELCOLOR#`,
  and variables built from those) take the new values before it runs, unless `!SetVariable` changed them:
  `[!UpdateMeter *][!Redraw]` recolors DynamicVariables meters without a reload. An `@Include` chosen by
  `#MACAPPEARANCE#` is read again only by a refresh. `Deskset --render` uses the Light appearance unless
  `--appearance dark` (or `--dark`) or `--appearance system`.
- Why: Deskset extension — Mac widgets are expected to follow light and dark mode and the accent color.
- Skin impact: none for Windows skins (the names are not Rainmeter's). On Windows the variables are undefined, so a
  cross-platform skin should give fallbacks in its own variables.
- Status: Deskset extension

### Clock, week and temperature variables (`#MACCLOCKHOURS#`, `#MACFIRSTWEEKDAY#`, `#MACTEMPERATUREUNIT#`)
- Windows (Rainmeter): no such built-in variables; skins keep a 12/24-hour option, a week start and a unit of their own.
- Mac (Deskset): three more dynamic built-in variables follow the Mac's own settings. `#MACCLOCKHOURS#` is `12` or `24`
  (System Settings → General → Date & Time → 24-hour time; without that switch, the region's clock). `#MACFIRSTWEEKDAY#`
  is the first day of the week, `0` (Sunday) … `6` (Saturday), counted as the Time measure's `%w` counts (Language &
  Region → First day of week). `#MACTEMPERATUREUNIT#` is `C` or `F` (Language & Region → Temperature; without it, the
  region's unit for weather: °F in the United States, the Bahamas, Belize, the Cayman Islands, Palau and Puerto Rico).
  They work like the appearance variables and share their trigger: `[Variables]` and `!SetVariable` cannot set them,
  options see changes with `DynamicVariables=1`, and a change of one of these settings counts as a change of the
  appearance, so every skin that uses any of the ten `#MAC…#` variables (or writes `MacOnAppearanceChangeAction` itself)
  runs `MacOnAppearanceChangeAction` (`[!Refresh]` by default), `[Variables]` built from them
  (`ClockHoursAuto=#MACCLOCKHOURS#`) updated first; a switch between light and dark runs it in skins that use only these
  three as well. The app reads them again when macOS reports a locale change or one of the preferences behind them
  changes. The weather plugins' defaults use the same settings (their default times follow `#MACCLOCKHOURS#`,
  `Units=Auto` takes the unit of `#MACTEMPERATUREUNIT#`), so the two always agree. `Deskset --render` uses a 24-hour
  clock, weeks from Sunday and °C, so renders are the same on every Mac, unless `--clock-hours 12|24|system`,
  `--first-weekday 0-6|system` or `--temperature-unit C|F|system` say otherwise.
- Why: Deskset extension — an "Automatic" setting in a skin (a clock that follows the 12/24-hour switch, a calendar
  that starts the week where the user does, a temperature in the user's unit) needs the Mac's choices.
- Skin impact: none for Windows skins. On Windows the names are undefined; a cross-platform skin keeps its own
  setting with an Auto value (`ClockHours=Auto`, `ClockHoursAuto=#MACCLOCKHOURS#`, read as `[#ClockHours[#ClockHours]]`).
- Status: Deskset extension

### Formulas
- Windows (Rainmeter): the operators and functions of /manual/formulas/; precedence is not documented; `.5` must be
  written `0.5`; operands of `&&` / `||` "must" be in parentheses; `?:` nests at most 30 deep.
- Mac (Deskset): C-like precedence, lowest to highest: `?:`, `||`, `&&`, `= <>`, `< > <= >=`, `|`, `^`, `&`, `+ -`,
  `* / %`, unary `- + ~`, `**` (right-associative, tighter than a unary minus on its left: `-2**2` = -4). Division
  or modulo by zero and non-finite results give 0; `%` is C `fmod` (`-7 % 3` = -1); bitwise operators work on whole
  numbers; `Round(x)` rounds half away from zero; `Min` / `Max` accept more than two arguments. Leniencies: `.5`,
  `5.`, exponents (`1e3`), `0b` / `0o` / `0x` prefixes (lower case) in every formula, `&&` / `||` without
  parentheses, `==` for `=`, no nesting limit. A plain number option reads its leading number (`12px` → 12).
- Why: judgment calls where the manual is silent; a formula must never crash or return NaN.
- Skin impact: none for valid formulas; formulas that Rainmeter rejects may work on the Mac.
- Status: identical (+ leniencies)

### Number formatting (NumOfDecimals, AutoScale, Scale, Percentual)
- Windows (Rainmeter): AutoScale `0`, `1`, `1k`, `2`, `2k` with units "k, M, G"; the history mentions a consistent
  space before the unit; Scale with a decimal point "will also display decimals".
- Mac (Deskset): units k, M, G, T (T the largest); `1m` / `1g` / `1t` / `2m` / `2g` / `2t` are accepted as an extension;
  the space is always added, even without a unit (Mnml Drives' `Text="%1 %"` with AutoScale=1 shows "96.2  %",
  Enigma's System percentages "81.6 %"; not checked against Windows); the unit is chosen from the unrounded value
  (1024 → "1.0 k"); Scale with a decimal point shows 1 decimal unless NumOfDecimals is set; Percentual is clamped to
  0–100; rounding follows printf (ties to even: 2.5 → "2"), "-0" prints as "0"; NumOfDecimals is limited to 0–30.
- Why: judgment calls where the manual is silent.
- Skin impact: an AutoScale value may differ from Windows by a space or a last-digit rounding.
- Status: emulated

### Time and Uptime formats
- Windows (Rainmeter): Time `Format` uses strftime codes with the `#` flag (/manual/measures/time/); the value is
  seconds since 1601; Uptime uses `%1`…`%4` with printf-style specs; FormatLocale / TimeStampLocale use Windows
  locale data.
- Mac (Deskset): the same codes. Judgments: `%r` is "10:55:03 PM" (upper case, like `%p`); `%Z` is the English zone
  name; unknown codes (`%Q`) are shown as written; an empty Format is `%H:%M:%S`; with Format set, the number value
  is the leading number of the text; TimeZone accepts fractional hours (5.5) and is clamped to ±18 h; TimeStamp
  parsing is lenient (fewer digits, any case, trailing text ignored); AddDaysToHours defaults to 1 as documented.
  Uptime's number keeps fractions of a second (`[MeasureUptime:]` is 1234567.891…), so a skin can time an
  animation with it. Locale formats (`%c`, `%x`, `locale-date`) come from macOS (ICU) data and can differ from
  Windows' (e.g. a two-digit year in German `%c`).
- Why: judgment calls where the manual is silent; macOS locale data.
- Skin impact: localized dates may be spelled slightly differently.
- Status: emulated

### TimeStamp formulas and empty-input compatibility
- Windows (Rainmeter): [TimeStamp](https://docs.rainmeter.net/manual/measures/time/#TimeStamp) accepts a numeric
  timestamp or a formula defining one. [Formulas](https://docs.rainmeter.net/manual/formulas/) in numeric options
  need enclosing parentheses. [TimeStampFormat](https://docs.rainmeter.net/manual/measures/time/#TimeStampFormat)
  requires a matching TimeStamp and reports an error when it is missing or does not match.
- Mac (Deskset): unmasked, parenthesized TimeStamp values use the same formula evaluator as other numeric options,
  including variable and measure references. Evaluation happens when options are read: static values remain fixed,
  `DynamicVariables=1` rereads them on updates, and `!SetOption` requests a reread. A nonempty TimeStampFormat keeps
  its nonempty text input, even if it starts with a number or parentheses. Missing, explicitly empty and
  variable-resolved empty TimeStamp values retain Deskset's existing current-clock fallback, with or without a
  mask. Nonempty invalid input retains the existing timestamp-zero fallback and one diagnostic per measure
  instance. DST codes retain their existing local-time behavior.
- Why: implement the documented input forms without interpreting formatted date text as a numeric prefix or
  changing the [dynamic-variable lifecycle](https://docs.rainmeter.net/manual/variables/#DynamicVariables).
  The manual requires an error for missing formatted input but does not distinguish an absent option from an
  explicit or variable-resolved empty value, or define its numeric fallback or diagnostic frequency. Original
  runtime behavior for those cases has not been verified. Stricter empty-input validation is deferred rather
  than changing existing skins' initialization or requiring skin migration in this formula-support change.
- Skin impact: timestamp arithmetic works without an intermediate Calc measure; existing empty-input skins,
  including the unmodified Countdown, keep their prior behavior and do not require a new Disabled option.
- Status: formula support emulated; empty-input fallback is a retained Deskset compatibility deviation, not a
  claim of full Rainmeter parity. Regression fixtures: `TimeMeasureTests.swift`
  (`swift run DesksetSelfTest "Time measure:"`).

### Actions, bangs and Substitute
- Windows (Rainmeter): `[!Bang arg "arg with spaces"]`, magic quotes `"""…"""`, legacy `!Rainmeter…` bang names
  (/manual/bangs/); Substitute pairs and RegExpSubstitute use PCRE (/manual/measures/general-options/substitute/).
- Mac (Deskset): the same syntax. Judgments: bang names are case-insensitive; a quote starts a quoted argument only at
  the beginning of a word; with three or more quotes in a row the last three close the argument; brackets inside
  quotes do not end the bang; text between bracketed bangs is ignored; `!Execute` nesting stops after 8 levels.
  Plain substitution is case-sensitive; `'a':'b'` (single quotes on both sides) is accepted although the manual says
  it fails; an empty pattern only replaces an empty value. Regular expressions are PCRE patterns translated to ICU:
  `(?U)`, lookarounds and named groups work; `(?|…)` renumbers groups, `\K` is dropped, conditionals become plain
  alternatives, backtracking verbs are dropped, recursion is not supported; `\w`, `\d` and `(?i)` are
  Unicode-aware. Shared regex compilation uses LF line separators for `.`, `^` and `$`, including multiline
  anchors under `(?m)`; `(?s)` still lets dot match LF. CR and U+2028 remain ordinary input to these constructs:
  strings are not normalized. `\s` and `\R` keep ICU semantics; `\N` is translated to `[^\n]`. Explicit
  `(*CR)`, `(*LF)`, `(*CRLF)`, `(*ANYCRLF)`, `(*ANY)`, `(*BSR_ANYCRLF)` and `(*BSR_UNICODE)` controls are still
  stripped, so their requested conventions are not supported. Each regex operation stops after 1 second of
  CPU time (at most 10 seconds of real time on a busy Mac).
- Why: ICU instead of PCRE; judgment calls where the manual is silent. Deskset selects LF using
  [ICU's Unix line mode](https://unicode-org.github.io/icu-docs/apidoc/released/icu4c/uregex_8h.html).
  [PCRE's default build convention is LF](https://www.pcre.org/original/doc/html/pcrebuild.html), but build and
  compile options or [pattern controls](https://www.pcre.org/original/doc/html/pcrepattern.html) can override it;
  the newline configuration of Rainmeter's binary has not been verified.
- Skin impact: common patterns (`(?siU)<tag>(.*)</tag>`) behave the same; patterns that depend on CR / Unicode line
  boundaries or explicit newline / BSR controls can differ. In HMNmeter's service output, `State.*#CRLF#` now
  consumes the CR before LF; the skin's following LF-removal and whitespace-trim pairs yield `Running` / `Stopped`.
- Status: identical (common cases) / partial (exotic PCRE)

### Running Windows programs
- Windows (Rainmeter): `["Program.exe" "arguments"]` and `!Execute ["…"]` run a program, script or shortcut, often one
  that ships with the skin (`#CURRENTPATH#Tool.exe`, a `.bat` file, a `.lnk` shortcut).
- Mac (Deskset): URLs, files, folders and Mac apps open as on Windows (a Mac app gets the files and URLs among the
  arguments). A Windows program, script or shortcut (`.exe`, `.com`, `.bat`, `.cmd`, `.scr`, `.pif`, `.msi`, `.vbs`,
  `.vbe`, `.js`, `.jse`, `.wsf`, `.wsh`, `.ps1`, `.lnk`, `.ahk`) is not opened, even when the file exists; the skin's
  log says "Cannot run … (Windows programs are not supported)".
- Why: macOS cannot run them, and handing one to Finder only brings up its "macOS doesn't support Microsoft Windows
  applications" alert, at whatever moment the skin runs the action.
- Skin impact: tools that come with a skin (voice lines, configuration programs) do nothing; the rest of the action
  runs.
- Status: not supported

### Update interval and Counter
- Windows (Rainmeter): `Update` minimum 16 ms, -1 = once; the Calc `Counter` "only resets when the skin is unloaded
  and then loaded again - not when the skin is refreshed".
- Mac (Deskset): `Update` below 16 (including 0) is raised to 16; -1 updates once; Counter continues across a refresh.
- Why: as documented.
- Skin impact: none.
- Status: identical

---

## 4. Measures

### Measure actions that update their own measure
- Windows (Rainmeter): [IfActions](https://docs-v5.rainmeter.net/manual/measures/general-options/ifactions/),
  [IfConditions](https://docs-v5.rainmeter.net/manual/measures/general-options/ifconditions/) and
  [IfMatchActions](https://docs-v5.rainmeter.net/manual/measures/general-options/ifmatchactions/) normally fire when
  their condition changes; `IfConditionMode=1` / `IfMatchMode=1` instead fire on every update.
  [OnChangeAction](https://docs-v5.rainmeter.net/manual/measures/general-options/#OnChangeAction) ignores the initial
  value and runs on subsequent number or string changes. [!UpdateMeasure](https://docs-v5.rainmeter.net/manual/bangs/#UpdateMeasure)
  updates immediately, even from an action. The manual does not define the ordering of overlapping action passes.
- Mac (Deskset): action state and the change baseline are recorded before their respective callbacks run. A finite
  self-update can finish without a conflicting state access or duplicate change notification. Numbered conditions
  and matches retain their option identities across a nested option reread; removed entries are skipped, and surviving
  entries use their latest state. Each later check uses the current value, including any nested update's result. Every actual update
  still runs OnUpdateAction, and the existing recursion/work limits still stop genuinely self-triggering loops.
- Why: the documented bangs may re-enter measure updates. Using current values and option identities after a nested
  update is a judgment call for the unspecified ordering, avoiding stale state overwriting a newer result.
- Skin impact: finite action chains no longer crash or produce repeated change actions; existing skins need no changes.
- Status: emulated (nested ordering judgment; ordinary action behavior unchanged)

### Measures that "were previously a plugin"
- Windows (Rainmeter): SysInfo, Process, WebParser, RecycleManager, MediaKey, NowPlaying and WiFiStatus pages each
  say the measure "was previously a plugin measure" and "still works with those forms": `Measure=Plugin` with
  `Plugin=Name`, `Name.dll` or `Plugins\Name.dll`.
- Mac (Deskset): those forms are the built-in measure (evidence: Simple Clean Greets and FluentDash11 use
  `Plugin=SysInfo`). Measures registered by other modules (Lua, bundled plugins) are found either way: a former
  plugin registered as `Plugin=` also answers `Measure=Name` and vice versa (RecycleManager by the core plugins;
  NowPlaying, MediaKey and WiFiStatus by the app). `Plugin=PowerPlugin` is the engine's battery measure. Other names
  in the plugin form are not built-in measures (`Plugin=Calc` is not a Calc measure).
- Why: as documented.
- Skin impact: old skins written with the plugin syntax work without a compatibility note.
- Status: identical (RecycleManager: plugins.md; NowPlaying, MediaKey, WiFiStatus: media-ui.md; where DesksetCore runs
  without the app, these three give the neutral "provided by the Deskset app" note of §3)

### CPU
- Windows (Rainmeter): 0–100; `Processor=0` all cores, N core N.
- Mac (Deskset): from `host_processor_info` (user + system + nice ticks). Cores are the Mac's logical cores (on
  Apple silicon: performance and efficiency cores, no hyper-threading). The app's very first sample is the average
  load since boot (there is no previous sample to measure an interval against); after that, the load between
  samples. The manual does not say what the first value is.
- Why: Mach host statistics are the macOS source of CPU load; a first value of 0 fixed too narrow a window for skins
  without DynamicWindowSize (see "cpu meter" in §2).
- Skin impact: per-core graphs show the Mac's core count; the first value is plausible rather than 0.
- Status: emulated

### Memory, PhysicalMemory, SwapMemory
- Windows (Rainmeter): Memory = physical + page file ("commit charge"), SwapMemory = page file, PhysicalMemory =
  RAM.
- Mac (Deskset): following the manual's definitions with macOS swap standing in for Pagefile.sys: PhysicalMemory =
  RAM (used = app + wired + compressed memory, Activity Monitor's "Memory Used"); SwapMemory = RAM + swap (used =
  RAM used + swap used); Memory = both added (total = 2 × RAM + swap). `Free=1` (undocumented, used by skins) gives
  total − used. MaxValue is automatic.
- Why: macOS has no page file of a fixed size; swap files grow on demand.
- Skin impact: Mac users may expect SwapMemory to be swap only; Memory / SwapMemory percentages have no Activity
  Monitor counterpart.
- Status: emulated

### NetIn / NetOut / NetTotal
- Windows (Rainmeter): bytes per second; `Interface` = Best (default), 0 = all, N or an adapter name.
- Mac (Deskset): Best = the active interface (wired preferred over Wi-Fi); 0 = all active interfaces except VPN
  tunnels, AWDL / low-latency WLAN, bridges and similar virtual ones (so traffic is not counted twice); a Windows
  adapter name or alias (`Wi-Fi`, `Ethernet`, `Intel(R) …`) or an index that does not exist falls back to Best
  (logged once). Rates use the real time between samples; `Cumulative=1` reads the shared per-interface statistics,
  Counters. See [Cumulative network statistics](app.md#cumulative-network-statistics) for collection, storage and
  remaining Windows comparison items. Statistics are cleared by Debug → Network's Reset statistics or `!ResetStats`.
- Why: macOS interface names (en0, en1…) differ from Windows adapter names; virtual interfaces would double-count.
- Skin impact: skins that name a Windows adapter measure the active Mac interface instead.
- Status: emulated

### FreeDiskSpace
- Windows (Rainmeter): `Drive=C:`; Total, Label, Type, IgnoreRemovable.
- Mac (Deskset): every drive letter (`C:`, `D:`, `C:\`) is the startup volume `/` (so D:, E: repeat it); a bare name
  (`Data`) means `/Volumes/Data`; absolute paths work. On APFS the numbers are the container's (used = everything
  on the disk, as Finder reports). Type: Fixed / Removable / Network / CDRom / Ram from the volume's properties
  (USB hard disks count as Fixed).
- Why: macOS has no drive letters.
- Skin impact: several drive letters show the same volume; name a volume (`Drive=/Volumes/Backup`) for others.
- Status: emulated

### FreeDiskSpace `MacAvailable=1` (Finder's available space)
- Windows (Rainmeter): FreeDiskSpace reports the free space (the used space with `InvertMeasure=1`); there is no
  other figure.
- Mac (Deskset): `MacAvailable=1` reports the space Finder calls "available": the free space plus what macOS frees up
  by itself when an app needs room (purgeable space: caches, local snapshots, iCloud files kept on the Mac), macOS's
  "available capacity for important usage". The two can differ by tens of gigabytes (measured on one Mac: 13.6 GB
  free, 103 GB available). With `InvertMeasure=1` the measure reports the used space as Finder counts it; `Total`,
  `Label`, `Type` and `IgnoreRemovable` work as without the option. Volumes without that figure (disk images and
  non-APFS volumes read 0; network volumes) report their free space. Asking macOS takes 10–40 ms, so the app keeps a
  volume's reading for 30 seconds and makes the next one in the background, the old one answering meanwhile; a
  volume's first reading is waited for up to a quarter of a second. When it takes longer, the measure reads −1 with an
  empty string until the reading arrives (that −1 is never inverted or averaged), so a skin can show "loading".
- Why: Deskset extension — the free space leaves purgeable space out, so a disk that Finder shows 88 % full reads
  99 % full; a skin that shows storage the way the Mac does needs Finder's figure.
- Skin impact: none for Windows skins (Rainmeter ignores the option and reports the free space). Treat −1 as
  "loading" when you use the option.
- Status: Deskset extension

### SysInfo
- Windows (Rainmeter): SysInfoType values for OS, user, network adapters, monitors, time zone… (/manual/measures/sysinfo/).
- Mac (Deskset): monitor values (NUM_MONITORS, SCREEN_*, WORK_AREA*, VIRTUAL_SCREEN_*) in points, monitor 1 = the
  primary screen; SCREEN_SIZE / WORK_AREA formatted "1920 x 1080"; TIMEZONE_* with Windows sign conventions
  (TIMEZONE_ISDST = -1 for zones without DST); OS_BITS 64; OS_VERSION / OS_PRODUCT_NAME name macOS; USER_NAME,
  COMPUTER_NAME, IP / MAC / adapter types from the app; DOMAIN_WORKGROUP is the SMB workgroup ("WORKGROUP" by
  default). Documented types without a Mac answer (USER_SID, ADAPTER_GUID) give 0 / "" and a compatibility note, and
  a String meter showing only such a value keeps one line of height (see §2); a type the manual does not list (a
  typo) gives 0 / "" and a log line.
- Why: some types are Windows concepts (domain / workgroup, adapter aliases of Windows).
- Skin impact: monitor sizes are in points; network adapter types need a Mac interface (see NetIn).
- Status: emulated / partial

### Registry
- Windows (Rainmeter): reads any registry value (REG_SZ → string, numeric strings also set the number; DWORD /
  QWORD → numbers; OutputType SubKeyList / ValueList).
- Mac (Deskset): the registry does not exist. The values skins commonly read for machine facts are answered with
  macOS equivalents (keys and names case-insensitive; `WOW6432Node` and `ControlSet00N` read like the current ones):
  - `HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion`: ProductName (as SysInfo OS_PRODUCT_NAME, e.g. "macOS
    Tahoe"), CurrentVersion ("26.5"), CurrentMajorVersionNumber / CurrentMinorVersionNumber (numbers),
    CurrentBuild / CurrentBuildNumber / BuildLab(Ex) (macOS build, e.g. "25F71"), DisplayVersion / ReleaseId
    ("26.5.1"), UBR (patch number), RegisteredOwner (full user name), RegisteredOrganization (""),
    InstallationType ("Client"); `…\WinSat` PrimaryAdapterString = the chip name on Apple silicon (its GPU is part
    of the chip), the graphics processor's name on an Intel Mac (from the I/O Registry; a discrete AMD / NVIDIA GPU
    before the integrated Intel one).
  - `HKLM\HARDWARE\DESCRIPTION\System\CentralProcessor\N` (N < number of cores): ProcessorNameString (CPU brand,
    e.g. "Apple M4 Pro"), ~MHz (0 when unknown, as on Apple silicon), VendorIdentifier, Identifier; SubKeyList of
    CentralProcessor lists the cores.
  - `HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment` (the system environment variables):
    NUMBER_OF_PROCESSORS (logical cores, a string like "12" whose number is also set), PROCESSOR_ARCHITECTURE
    (ARM64 / AMD64), PROCESSOR_IDENTIFIER (the CPU brand string; Windows has "Intel64 Family 6 Model …");
    `…\Control\ComputerName\(Active)ComputerName` ComputerName. The other variables of that key (OS, ComSpec,
    Path, TEMP, windir, PROCESSOR_LEVEL / _REVISION…) name Windows things and are not emulated.
  - `HKCU\Volatile Environment` USERNAME, USERPROFILE; `HKCU\…\Explorer\Shell Folders` / `User Shell Folders`
    Desktop, Personal, My Music, My Pictures, My Video, Downloads → the folders in the home directory.
  - `HKCU\Control Panel\Desktop` Wallpaper: the path of the current desktop picture of the primary screen (the one
    with the menu bar; "" when the desktop shows no picture file), read again at every update of the measure because
    it changes while the skin runs (the other values are read once). The engine asks its data source
    (`SystemDataSource.desktopPicturePath()`); where the data source cannot tell, the value is not emulated (0 / ""
    and a compatibility note). The app answers it (and `--render` too) from `NSWorkspace.desktopImageURL(for:)`,
    looked at every 2 seconds at most. When the desktop picture is a folder of rotating pictures, macOS does not say
    which of them is showing: the value is the folder's first picture by name (the picture Chameleon `Type=Desktop`
    samples too), or "" when the folder holds no picture; the folder is listed on a background queue (never while
    the skins update), so the value is "" until that first look has finished — the measure shows the picture at
    its first update after that, so one with a large `UpdateDivider` (Enigma's Layout options: 30) shows it that
    much later — and then follows the folder every 30 seconds.
  Everything else reads 0 / "" and is listed once as a compatibility note. Not emulated on purpose: video memory
  (`…\Control\Class\{4d36e968-…}\000N` HardwareInformation.qwMemorySize) — Apple silicon GPUs have no memory of
  their own (they share the unified memory), so no number would mean the same thing.
  Keys the corpus reads: CurrentVersion (HMNmeter2's Network Meter, to tell Windows 7 from 8+: "26.5" counts as
  the newest), WinSat PrimaryAdapterString (FluentDash11 GPU and SYSINFO), NUMBER_OF_PROCESSORS (Enigma Process:
  `Scale=([MeasureCores]*100000*#ProcessInterval#)` turns AdvancedCPU's CPU time into percent; its process list
  shows plausible percentages), Wallpaper (Enigma Options → Layout: a thumbnail of the wallpaper), qwMemorySize
  (FluentDash11 GPU: total VRAM, shown as 0 GB).
- Why: skins show the Windows version or the CPU / GPU name, scale per-process CPU time by the core count, or show
  the wallpaper; a Mac answer is more useful than an empty row.
- Skin impact: version comparisons meant for Windows builds (e.g. `CurrentBuild >= 22000` for Windows 11) see a
  macOS build string such as "25F71", which is not a number (its number value is 0). Skins reading video memory
  show 0. With rotating desktop pictures a wallpaper thumbnail may show another picture of the folder than the one
  on screen; a dynamic or aerial desktop shows whatever file macOS names for it (a still picture) or nothing.
- Status: emulated (a fixed set of values)

### Windows-only measures and plugins
- Windows (Rainmeter): built-in Windows measures and third-party plugin DLLs.
- Mac (Deskset): many of them are reimplemented by other modules, which the engine asks first (`MeasureRegistry`):
  plugins.md (CoreTemp, SpeedFan, AdvancedCPU, UsageMonitor, PerfMon, RecycleManager, ResMon, WindowMessage, …),
  audio.md (AudioLevel, Win7AudioPlugin), media-ui.md (NowPlaying, iTunes, MediaKey, WiFiStatus, InputText,
  FrostedGlass, …), lua.md (`Measure=Script`). Whatever no module provides — any other Windows DLL — gives 0 / ""
  (and `!CommandMeasure` does nothing) with the note `Plugin "X" is a Windows plugin and is not supported`, and
  never crashes the skin. String meters showing only such a value keep one line of height (see §2). The plugins the
  app provides always exist in the app; only where DesksetCore runs without it do they fall back, with a neutral
  note (§3, "Compatibility notes shown to users").
- Why: they read Windows-only APIs or are Windows DLLs.
- Skin impact: the parts of a skin that show an unprovided plugin stay empty.
- Status: not supported (engine fallback; see the other files for what is reimplemented)

### Other measure judgment calls
- Windows (Rainmeter): the manual does not settle these details.
- Mac (Deskset):
- Range tracking (Measures → Percentage): Calc, Net (without InSpeed / OutSpeed), WebParser, Script (lua.md) and
  the core plugins whose values change (plugins.md) without MinValue / MaxValue widen their range from 0…1 by the
  values seen; `MaxValue=100` alone gives 0…100.
- Update order of one measure (not documented): compute → range → average → invert → IfConditions →
  IfAbove/IfBelow/IfEqual → IfMatch → OnChangeAction → OnUpdateAction. IfAbove/IfBelow re-arm once the value is no
  longer above/below; IfEqual compares rounded values. IfAbove/Below/EqualAction without its Value option never
  fire (no default documented).
- Loop: always moves from StartValue towards EndValue by |Increment|.
- Time: numbers are local wall-clock seconds since 1601 in whole seconds.
- PowerPlugin: Percent 100 and ACLine 1 on Macs without a battery; Lifetime -1 / "Unknown" while unknown; Hz / MHz
  are the rated clock on Intel Macs and the faster CPU cluster's current clock on Apple silicon (the hardware
  sensors' `frequency.cpu`, plugins.md "Hardware sensors").
- Process: `.exe` is dropped from ProcessName (`Firefox.exe` → Firefox); Mac process names often differ from the
  Windows executable names.
- Why: judgment calls where the manual is silent.
- Skin impact: edge cases only (a constant Calc bound to a Bar needs MaxValue, as in Rainmeter).
- Status: emulated

---

## 5. Meters and drawing

### Bound measures (`MeasureName`, `MeasureName2`…)
- Windows (Rainmeter): `%1`, `%2`… in Text / ImageName are the values of MeasureName, MeasureName2…
- Mac (Deskset): `%N` and single-measure meters (Bar, Roundline, Rotator, Bitmap, Image without `%N`) use the measure
  of `MeasureNameN` exactly — a `MeasureName` that names no measure leaves slot 1 empty instead of moving
  `MeasureName2` into it. `%N` is replaced in one pass (a value containing "%2" is not substituted again).
- Why: as documented; the earlier "first found measure" binding was a bug.
- Skin impact: none.
- Status: identical

### Image files
- Windows (Rainmeter): "If no file extension is included, .png is assumed." Supported: png, jpg, bmp, gif, tif, webp, ico.
- Mac (Deskset): `.png` is added when the name has no extension and no file of exactly that name exists (an existing
  extensionless file is used as is); a name with a non-image extension (a measure value like "12.5") also gets
  `.png` unless the exact file exists. Extensions: png jpg jpeg jpe bmp dib gif tif tiff webp ico heic. Files are
  checked against the disk on every use, so edited images show up without DynamicVariables. Images larger than
  8192 px per side are downsampled.
- Why: leniencies that cannot break a valid skin; the size cap bounds memory.
- Skin impact: none for normal images.
- Status: identical (+ leniencies)

### Image options
- Windows (Rainmeter): General Image Options (/manual/meters/general-options/image-options/); order of operations
  and colour maths not documented.
- Mac (Deskset): ImageFlip before ImageRotate (clockwise); crop and rotate after EXIF orientation; areas of an
  ImageCrop outside the image are transparent; ImageTint multiplies (white = unchanged; Greyscale + tint recolors);
  Greyscale uses Rec. 601 weights (the ColorMatrix guide's example uses 0.33/0.59/0.11); ColorMatrix replaces
  ImageTint/ImageAlpha, Greyscale still applies first; missing ColorMatrix rows / values keep the identity.
  PreserveAspectRatio with only one of W/H follows the aspect ratio unless `PreserveAspectRatio=0` is written.
  Masks keep the more transparent alpha of image and mask. `UseExifOrientation=1` is honoured for Image, Bar, Bitmap,
  Button, Rotator and Background (default 0: the pixels as stored). Histogram's Primary, Secondary and Both image
  rotation and ColorMatrix options are supported (`docs/COMPATIBILITY.md` §4.2).
- Why: judgment calls where the manual is silent; CoreGraphics rotation and scaling.
- Skin impact: tinted / greyscaled images may differ slightly in tone.
- Status: emulated / partial

### SF Symbols as images (`ImageName=sf:cpu.fill`)
- Windows (Rainmeter): an image option names a file; `sf:cpu.fill` would be a missing file.
- Mac (Deskset): an image name written `sf:<symbol name>` draws that SF Symbol, in Image meters (`ImageName`, also
  from a measure's value, and `MaskImageName`), `ButtonImage`, `BarImage` and the skin's `Background`. ImagePath does
  not apply. The symbol is white, so the general image options color it as a white picture: ImageTint gives its color,
  ImageAlpha, Greyscale, ColorMatrix, ImageFlip, ImageRotate, ImageCrop (in points), Tile and ScaleMargins work.
  Options: `MacSymbolSize` (points, default 16) sets its natural size, used when the meter has no W / H;
  `MacSymbolWeight` = Ultralight, Thin, Light, Regular (default), Medium, Semibold, Bold, Heavy, Black;
  `MacSymbolRendering` = Monochrome (default: the whole symbol white, the parts it knocks out transparent),
  Hierarchical (white, its secondary layers more transparent: ImageTint gives one color in several strengths),
  Multicolor (the symbol's own colors as drawn in Dark Mode, its plain layers white; ImageTint multiplies every color,
  so leave it white to keep them) or Palette (colors of the skin's choosing, see the next entry). It is rendered at the pixels it covers (drawn size × backing scale, up to 64 pixels
  per point: a 16-point symbol stays sharp drawn 512 points wide on a Retina display). With both W and H an Image
  meter's symbol keeps its shape (PreserveAspectRatio defaults to 1; 0 stretches it), unless ScaleMargins is set: it
  then defaults to 0, where ScaleMargins nine-slices the symbol (a capsule stretched to any width). A Button uses the
  symbol for all three states and draws it at half opacity while pressed. A name macOS does not have gives a
  compatibility note (once) and draws nothing; when the name comes from a measure and changes to one macOS has, the
  note goes. `sf:` with no name (`sf:%1` or `sf:[MeasureIcon]` before the measure has a value) draws nothing and is
  not noted, as an empty image name. Bitmap, Rotator and Histogram images cannot be symbols (a compatibility note;
  nothing is drawn): they need a strip of frames or a picture at its pixel size.
- Why: Deskset extension — SF Symbols are the Mac's icon set; skins can use them without shipping image files.
- Skin impact: none for Windows skins. On Windows such a skin shows missing images.
- Status: Deskset extension

### Palette symbols (`MacSymbolRendering=Palette`, `MacSymbolColors`)
- Windows (Rainmeter): no SF Symbols (see the entry above).
- Mac (Deskset): `MacSymbolRendering=Palette` draws each layer of an SF Symbol in a color of the skin's choosing:
  `MacSymbolColors=c1|c2|c3` gives the colors of its primary, secondary and tertiary layers (any color option value,
  with its alpha; `#Variables#`, formulas and a measure's value work, as in any option). Which part of a symbol is in
  which layer is Apple's design: `cloud.sun.fill` has the cloud first and the sun second, `sunrise.fill` the arrow and
  horizon first and the sun second. A layer past the last color takes the last color, as macOS draws it; an entry that
  is not a color is white, so the layers after it keep theirs; empty entries at the end are dropped and colors after
  the third ignored. Without any color, Palette draws as Monochrome (white). `MacSymbolColors` is ignored with the
  other renderings. The general image options work on the colored symbol as on a colored picture: ImageTint multiplies
  the colors (leave it white), ImageAlpha fades them. MacWeather's `Type=SymbolPalette` gives the colors for the
  current weather symbol (`weather.md`).
- Why: Deskset extension. Multicolor draws some symbols in white on any look (Apple's weather symbols paint their
  clouds white in Light as in Dark Mode), and a skin cannot choose its colors; a palette gives, for example, a yellow
  sun on a cloud in the text's color in both looks.
- Skin impact: none for Windows skins.
- Status: Deskset extension

### Decoding an image at the size it is drawn (`MacDecodeSize=Drawn`)
- Windows (Rainmeter): an image file is loaded whole; there is no option for its decoded size.
- Mac (Deskset): `MacDecodeSize=Drawn` on an Image meter decodes the file at the pixels it covers where it is drawn:
  W × H times the display's backing scale, the larger of the two scales (the smaller with PreserveAspectRatio=1),
  rounded up to 64 pixels, never more than the file has; `File` (the default) decodes the whole file (up to 8192 px
  per side). Sizes, ImageCrop and hit tests stay in the file's pixels; EXIF orientation, masks and the other image
  options work as usual. Tiled images (`Tile=1`) and symbols are decoded as usual. Separately, the size and EXIF
  orientation of a file of 4 megapixels or more are read from its header, so asking for them decodes nothing.
- Why: Deskset extension — a 48-megapixel photo decoded whole takes about 186 MB and several hundred milliseconds;
  shown in a 360-point frame it needs a few MB. Photo Frame, the default suite's slideshow, uses it.
- Skin impact: none for Windows skins; on Windows the option is ignored and the file is loaded whole.
- Status: Deskset extension

### Bar, Bitmap, Button
- Windows (Rainmeter): /manual/meters/bar/, …/bitmap/, …/button/ and Tips → Button Images.
- Mac (Deskset): Bar fill lengths are whole pixels; BarImage is drawn at its own size and BarBorder ends are always
  drawn. Bitmap / Button strips are horizontal when the image is wider than tall; BitmapZeroFrame and transitions
  as documented, BitmapAlign like StringAlign. Button: ButtonCommand ignores transparent pixels; a Button with its
  own LeftMouseUpAction etc. still runs it — an action removed with `!ClearMouseAction` no longer counts, a disabled
  one still catches the event. ImageFlip flips each frame in place.
- Why: judgment calls where the manual is silent.
- Skin impact: none expected.
- Status: emulated

### Roundline and Rotator
- Windows (Rainmeter): /manual/meters/roundline/, …/rotator/; several defaults and the modulo details are not
  documented.
- Mac (Deskset): undocumented defaults: StartAngle 0, RotationAngle 2π, LineStart 0, LineLength 0. ValueRemainder
  uses a floating-point modulo (hands move smoothly), negative values wrap into 0…R, MinValue/MaxValue are ignored
  in that mode. No bound measure = 100 % for both meters. Solid with ControlStart/ControlLength draws a sector with
  both radii at the current percentage; Solid with ControlAngle=0 fills the whole circle. Rotator images are drawn at
  their pixel size, not clipped to W×H; rotated images are always smoothed.
- Why: the documented clock example only works this way; the rest are judgment calls.
- Skin impact: clock hands move smoothly between seconds when the value is fractional.
- Status: emulated

### Line and Histogram
- Windows (Rainmeter): /manual/meters/line/, …/histogram/.
- Mac (Deskset): GraphOrientation=Horizontal is the vertical graph turned 90° clockwise; history not yet filled reads
  as 0 (a flat line across the graph at first); without AutoScale the range is the lowest MinValue to the highest
  MaxValue (Line) or each measure's own range (Histogram); with AutoScale one range from the recorded samples;
  HorizontalLines draws 3 lines at the quarters; LineColor defaults to white; hidden meters keep sampling and
  `!UpdateMeter` adds a sample.
- Why: judgment calls where the manual is silent.
- Skin impact: a new graph starts flat instead of growing from one edge.
- Status: emulated

### Shape
- Windows (Rainmeter): /manual/meters/shape/ (Direct2D geometry).
- Mac (Deskset): W/H from the stroked bounds rounded to whole pixels (matches the manual's screenshots); Miter joins
  past the limit are beveled; dashes restart per figure; shapes are always anti-aliased; `StrokeType` and a Combine
  `Consume` flag are accepted extensions. An empty required parameter counts as 0 — FluentDash11 draws its buttons
  with `Rectangle ,,100,50,8` and the author's screenshot shows them at the meter's X/Y (`Rectangle ,,,` or a missing
  parameter is still an error). Combined shapes' bounds are an upper bound.
- Why: CoreGraphics instead of Direct2D; the empty-parameter rule follows the author's screenshot.
- Skin impact: very sharp mitered corners and combined shapes can differ by a pixel.
- Status: emulated

### Mouse hit areas
- Windows (Rainmeter): fully transparent pixels of a skin are not clickable.
- Mac (Deskset): inside the skin, meter rectangles (Shape: its solid parts; Button: its opaque pixels) catch the
  mouse; clicks on fully transparent pixels of the window are left to macOS, which passes them to what is behind.
- Why: AppKit hit-tests borderless transparent windows by pixel alpha.
- Skin impact: a meter with an invisible SolidColor=0,0,0,1 background catches clicks, as on Windows. Glass
  (`MacGlass`, §9) catches clicks too, for its meter's own mouse actions.
- Status: identical

---

## 6. Mouse, bangs and actions

### !Delay
- Windows (Rainmeter): "the skin will be unresponsive" during the delay (the skin is blocked).
- Mac (Deskset): the rest of the action runs later on the main queue; the skin keeps updating; a refresh or unload
  cancels the pending part.
- Why: blocking the main thread would freeze every skin and the app.
- Skin impact: an update can run in the middle of a delayed action.
- Status: emulated

### OnFocusAction, OnUnfocusAction, OnWakeAction
- Windows (Rainmeter): run "at the very end of the update cycle".
- Mac (Deskset): focus actions run when the focus changes (an `Update=-1` skin never reaches another update);
  OnWakeAction runs at the end of the first update after the Mac wakes (right away for `Update=-1`).
- Why: see above.
- Skin impact: none expected.
- Status: emulated

### Formulas in bangs
- Windows (Rainmeter): "Measures in a (formula) … used in any Bang do not require DynamicVariables" (Dynamic cheat
  sheet).
- Mac (Deskset): a `!SetOption` value that is one parenthesized formula naming measures is evaluated when the bang
  runs; Calc `Formula` / `IfCondition` values set by `!SetOption` are stored as written (so they keep following
  their measures); `!SetVariable` / `!WriteKeyValue` formula results keep up to 10 decimals, trailing zeros removed.
- Why: judgment on the details.
- Skin impact: none expected.
- Status: identical

### Keyboard modifiers and scrolling
- Windows (Rainmeter): Ctrl overrides Draggable / SnapEdges while dragging; mouse wheel actions.
- Mac (Deskset): ⌘ replaces Ctrl (Ctrl-click opens the context menu on a Mac); scroll actions follow the physical
  direction (natural scrolling undone); a trackpad fires one scroll action per 24 points of movement.
- Why: macOS conventions.
- Skin impact: none.
- Status: emulated

### Tooltips and cursor
- Windows (Rainmeter): tooltips substitute `%N` with the String-meter format forced to AutoScale=1, 0 decimals;
  MouseActionCursor shows a hand over mouse actions.
- Mac (Deskset): the same forced format for every meter type; hover actions (MouseOver/MouseLeave) do not show the
  hand.
- Why: judgment where the manual is silent.
- Skin impact: none expected.
- Status: identical

### Bangs that are not supported
- Windows (Rainmeter): every bang in /manual/bangs/.
- Mac (Deskset): a documented bang the app cannot perform is a compatibility note; a name that is not a Rainmeter bang
  (a typo) is only logged.
- Why: see §3.
- Skin impact: none.
- Status: partial (see the app's notes for the individual bangs)

### App, menu and system bangs (`!SetWallpaper`, `!SetClip`, `!Play…`, `!SkinMenu`, `!Manage`, `!EditSkin`…)
- Windows (Rainmeter): an action is a list of bangs (`[!Bang1][!Bang2]…`, /manual/bangs/), carried out in the order
  they are written, each before the next.
- Mac (Deskset): the desktop skins run on a thread of their own (the engine thread, the default).
  - `!SkinMenu`, `!SkinCustomMenu`, `!TrayMenu`, `!SetClip` and `!SetWallpaper` suspend the remaining bangs of the
    current action without blocking the skin's thread: custom menu items are captured at that point on the target
    skin's executor, and the rest of the action resumes once the menu has closed (after any chosen item's action has
    been queued) or once the pasteboard or desktop picture has been updated on the main thread. Other skins and
    periodic updates keep running while a menu is open. A measure's own actions (IfCondition…, IfMatch…,
    OnChangeAction, OnUpdateAction) wait for one another in every mode: its OnUpdateAction runs after a menu opened by
    its IfTrueAction has closed, while the measures and meters after it in the same update go on. Whether Rainmeter
    runs those before or after the menu closes has not been compared on a Windows desktop.
  - `!Play`, `!PlayLoop`, `!PlayStop`, `!Manage`, `!About`, `!Debug` and `!EditSkin` (and host bangs sent from
    `OnCloseAction`) are carried out on the main thread after the current piece of skin work, without suspending the
    action. Loading, unloading and refreshing configs (`!ActivateConfig`, `!Refresh`…) always happened after the
    action, in every mode. With `SkinThreading=main` (for debugging) these bangs run in place.
- Why: menus, windows, the pasteboard, the wallpaper and sounds belong to the app's main thread, and a skin's thread
  never blocks waiting for it (docs/skin-threading.md §5.2).
- Skin impact: `[!SetVariable …][!SkinCustomMenu][!SetVariable …]` and `[!SetWallpaper "#@#Next.jpg"][!UpdateMeasure
  MeasureChameleon]` observe the expected order without a `!Delay` (Chameleon's colour palette sampling still finishes
  asynchronously in the background, as it always does). Non-modal windows (`!Manage`, `!About`…) open right after the
  action finishes.
- Status: emulated

### Bangs between skins in the experimental worker pool
- Windows (Rainmeter): bangs in an action are performed in their written order (/manual/bangs/).
- Mac (Deskset): `SkinThreading=pool` uses two shared workers. A bang addressed to another skin is queued on its
  worker, even when both skins share one. Bangs from one sender reach each target in order; their effects need not
  finish before the sender continues. A bang to the sending skin itself runs in place. The default `engine` mode
  retains in-place peer bangs on its shared thread, as does `main`.
- Why: skins keep a stable worker across refreshes; message semantics must not depend on which worker they share.
  Workers never wait for another worker to perform a bang.
- Skin impact: in pool mode, perform dependent work in the target skin after its received action; a later bang in the
  sender cannot assume another skin has already changed. On quit, close actions are queued in reverse load order,
  within the existing two-second total budget, before their targets close. When a worker stalls, the final 250 ms
  are reserved for the other worker; late close actions may then miss a target that has closed. This cutoff is logged.
- Status: emulated

### Mouse decisions while the engine thread is busy
- Windows (Rainmeter): the manual does not describe it; a skin takes a click with its meters as they are when the
  click comes (a meter a `MouseOverAction` has just shown takes it).
- Mac (Deskset): with the desktop skins on the engine thread (the default), the skin window decides at once, from the
  skin's last finished state (published after every update, action or mouse event the skin has handled), whether a
  press may drag the window, whether a right click opens the skin menu, whether a Button is under the pointer and
  which cursor to show; the skin runs the click's actions on its thread. All desktop skins share that thread, so while
  one skin keeps it busy (a Lua script or a drawing that takes seconds) the others' hover actions wait, and a click in
  that time is decided on what the skin looked like before the hover. Example: `MouseOverAction=[!ShowMeter Close]`,
  and Close has a `RightMouseUpAction` and a `LeftMouseDownAction`. A right click on Close before the hover ran opens
  the skin menu (and the RightMouseUpAction still runs when the thread gets to it); a left press there may drag the
  window. In the experimental `SkinThreading=pool` mode only skins on the busy worker wait; other workers continue.
  With `SkinThreading=main` these decisions are made on the live skin, after the hover.
- Why: the window has to answer macOS at once; waiting for a busy skin thread would freeze the app (the snapshot, §5.5
  of docs/skin-threading.md).
- Skin impact: only while another skin holds the thread for longer than it takes to move the pointer and click; none
  otherwise.
- Status: emulated

### Runaway actions
- Windows (Rainmeter): no documented limit.
- Mac (Deskset): actions that keep triggering each other stop after 20 000 steps per update / top-level action or 16
  levels of nesting (logged), and `!Update` inside an update is ignored, instead of hanging the app.
- Why: a skin must never hang the app.
- Skin impact: only skins that would hang.
- Status: Mac-only safety limit

---

## 7. Limits

### Safety bounds on sizes and counts
- Windows (Rainmeter): the manual gives no limits.
- Mac (Deskset): X, Y, W, H and meter frames within ±1 000 000 points; window sides 1…16 384 points; String meter text
  cut at 32 768 UTF-16 units, at most 4 096 inline ranges and 5 000 lines, FontSize 0…1000; images decoded at most
  8192 px per side, ImageCrop / canvases ≤ 32 768 px, colour-matrix bitmaps over 16 M pixels drawn without the
  transform; at most 500 distinct log-once messages and compatibility notes per skin and 256 pending `!Delay`s.
- Why: hostile or broken formulas must not exhaust memory or crash the app.
- Skin impact: none for real skins.
- Status: Mac-only safety limit

---

## 8. Known differences not fixed in this round

- EasyInfo: its "Digital-7 Mono" font is not in the package, so the LED digits use Arial (same on a Windows PC
  without that font). (Its `0x`-prefixed colors work now, see §3.)
- PogPack 1.3 (legacy package layout `PogPack 1.3\Skins\PogPack\…`): `@Include=#SKINSPATH#\PogPack\…` only
  resolves once the package is installed so that `PogPack` is a root config; rendered straight from the extracted
  folder its variables (fonts, sizes) are undefined. Installer's business, not the engine's.
- FluentDash11 Network: `SysInfoData=#Adapter0#` names a variable the skin never defines; on the Mac the adapter
  rows are empty and the rows below them overlap (a SysInfo value that is empty is not "unavailable data").
- FluentDash11 CPU / GPU: temperatures, clocks and fan speeds come from CoreTemp and from the third-party MSI
  Afterburner DLL, both read from the Mac's hardware sensors now (plugins.md "Hardware sensors", "MSIAfterburner");
  "VRAM Speed" is 0 on Apple silicon and total VRAM reads 0 (Registry, §4). The FrostedGlass blur is media-ui.md's.
- Lua-driven layouts (Enigma's Taskbar skin widths, calendars, notes, readers) run their scripts now (lua.md); their
  first update sees provisional meter geometry (§1).

### Inherited plugin selection
- Windows (Rainmeter): the [5.0 option-inheritance manual](https://docs-v5.rainmeter.net/manual/skins/inherit/)
  permits `Plugin` to be inherited; only `Meter`, `Measure` and the inheritance directive itself are excluded.
  The [5.0 RC1 release notes](https://www.rainmeter.net/changes-5.0/), dated October 12, 2026, retain
  `Measure=Plugin` alongside the new built-in measure forms. This check uses that explicitly linked v5 manual.
- Mac (Deskset): inherited `Plugin` is resolved before creating the measure. The child's own nonempty value wins,
  then later parents, with variables evaluated in the child section. Existing empty-value fallback and legacy
  plugin names, paths and `.dll` aliases are unchanged. Parent inheritance is not recursive. The current load's
  `SyntaxVersion` is selected before dispatch, so first load and refresh use the same environment-reference rules.
- Why: plugin selection must happen before type-specific option reads. The [Plugin manual](https://docs-v5.rainmeter.net/manual/measures/plugin/)
  disallows dynamic changes to the plugin name. The selected implementation remains fixed until refresh; dynamic
  option reads and `!SetOption Plugin` do not replace it. Editing the inherited plugin in source requests a reload
  rather than replacing a live implementation.
- Skin impact: reusable plugin templates no longer create unsupported, empty measures. No skin migration is needed;
  refresh an affected skin after upgrading. `Measure` and `Meter` must still be written directly on each section.
- Status: emulated. Regression coverage includes precedence, empty/absent options, disabled/paused startup, dynamic
  reads, reloads, an offline JSON parent/child flow and an unchanged legacy fixture. Windows runtime comparison is pending.

### Rainmeter 5.0 engine additions
- Windows (Rainmeter 5.0): `[Rainmeter] SyntaxVersion` (`1` default, `2` disables legacy `%Name%` environment
  expansion) / `[%Variable]` direct environment lookup / `AppVersion` (dotted `"5.0.0.x"` string form),
  `Update=<visible> | Invisible <invisible>` (`Invisible 0` pauses regular updates while hidden/occluded),
  `OnVisibilityChangeAction`, `OnDisplayMetricsChange` / `OnDisplayMetricsChangeAction`, `@Inherit=Sec1 | Sec2`
  (meters and measures), `[%EnvVar]` and (`SyntaxVersion=1`) `%EnvVar%`, `[$Skin…]`, `[$Display…]` / `[$DisplayDevice…@N]`, unbracketed
  measure names and `$Skin…`/`$Display…` variables in formulas, `!WriteKeyValue` `#CRLF#` expansion,
  `Group=a|b` / `Group=a&b`, 2-argument `[!SetOption Option Value]`, `!CommandMeasureGroup`, `!SetUpdate`,
  `!ForceEnableVisibleMode`, `!SetZoomFactor` / `!SetZoomFactorGroup`, colon-namespaced bangs (`!Skin:…`, cross-skin `!Skin:<Namespace>:<Command>`, `!TextEdit:…`, `!Loop:Reset`, `!ActionTimer:Execute/Stop`,
  `!RunCommand:Run/Close/Kill`, `!WebParser:Refetch/ClearResults` (retaining legacy `!WebParser:UpdateData/ResetData`),
  `!RecycleManager:EmptyBin/EmptyBinSilent/OpenBin`, `!Audio:…` (including signed relative `!Audio:SetVolume` keeping mute and signed `!Audio:SetOutputIndex`), `!NowPlaying:TogglePlay` / `!NowPlaying:…`, `!Mouse:StartCapture/StopCapture`,
  `!WindowMessage:Send`), `Measure=AudioLevel` `OnAudioStartAction` / `OnAudioEndAction`, `Measure=DragDrop` (`Action=None|Move|Copy|Shortcut|Delete`, `Path`, `Silent`,
  `OverrideExisting` / `ReplaceIfExists`, `ProcessAllFiles` / `$FileNr$`, `Parent`, `Bounds`, `OnDropAction` / `OnDroppedAction` / `OnEnterAction` /
  `OnLeaveAction` / `OnOverAction` / `[$File]`, folder `$Type$=folder`, screen `$MouseX$`/`$MouseY$`), `Measure=UsageMonitor` initial sampling before `UpdateDivider` and `Process V2` `Rollup=1`,
  NowPlaying `.webp` / `.avif` / `.ogg` cover decoding, `NumberConversionFormat=Locale` (`String` / `Registry` / `WebParser`),
  `TimeStampFormat` ISO 8601 tokens (`%F`, `%g`, `%G`, `%u`, `%V`, `%z`, `%Z`) and week/ordinal dates, Calc `UseRandomSeed`,
  Loop `ResetValue`, WebParser `JsonPointer` / `Header` / `UrlEncode`, `Meter=SVG` (`SVGImage`, `PreserveAspectRatio`, `Attribute` / `Attribute2…`,
  `[Meter:Attribute(selector, attr)]`), `Meter=TextEdit` (`[$Input]`, `[$Input:MatchN]`, `!TextEdit:*`, `Shift+Enter`, default `FocusBorderWidth=1` / `FocusBorderColor=0,0,0,0`),
  `Meter=Line` (`AutoScale=1` with `ScaleN`, `MiterLimit`), `[Rainmeter]` `BackgroundMode=2` `BackgroundMargins` and `UpdateMode` deprecation warning,
  `StringAlign=Justify…`, and Shape `LineJoin`.
- Mac (Deskset): the above are implemented (including display-occlusion detection for `Invisible` / `OnVisibilityChangeAction`,
  built-in `Measure=` aliases for former plugins alongside `Measure=Plugin`, and Skin Studio schema/highlighter/diagnostic
  support; Skin Packager is implemented in the Deskset app). The official 5.0 `!SetZoomFactor` and `!SetZoomFactorGroup` support
  a factor or Default; zoom uses integer percentages from 10–500%. Missing per-skin zoom inherits `DefaultZoom`;
  `ForceDefaultZoom` applies the global value without deleting overrides. Rendering and input coordinates follow
  effective zoom, and zoom changes request a redraw independently of regular updates. The zoom UI and
  Control-Option selection/DragGroup behavior are described in [App](app.md); Windows desktop comparison is pending.
  `!Skin:` commands accept an explicit skin target first; the four config aliases and the scope of omitted selectors
  are described below. `!SendKey` uses the existing Mac media-key backend ([Media and UI](media-ui.md#sendkey-rainmeter-50)).
  `Manage → Game mode`, CLI `[!Launch][!Bang]...` execution, and `#SETTINGSPATH#Crashes\` automatic crash dumps remain excluded.
- Status: identical / emulated (see `docs/COMPATIBILITY.md` §1 for the full table)

### SVG resources
- Windows (Rainmeter): [SVG meters](https://docs-v5.rainmeter.net/manual/meters/svg/) use the documented
  [Direct2D SVG subset](https://learn.microsoft.com/en-us/windows/win32/direct2d/svg-support). It includes
  linear/radial gradients, `defs`, local `use` references, `clipPath` and base64-encoded images through
  `xlink:href`. External image references and elements outside that subset are unsupported.
- Mac (Deskset): gradients support inherited stops and attributes, object-bounding-box/user-space units,
  transforms and pad/reflect/repeat spread. Definitions do not draw on their own; local references resolve
  forward declarations and stop at cycles. Clip children form a union, nested clips intersect, and group
  opacity is applied after the group is drawn. Embedded PNG/JPEG images preserve alpha and support
  `preserveAspectRatio` alignment, meet, slice and none. `AttributeN` resource changes invalidate captured
  drawing data; earlier snapshots retain their own resources.
- Limits: document size, nesting, reference expansion and embedded image memory are bounded. Unsupported
  or malformed resources are skipped. Other embedded image codecs have not been confirmed.
- Verification: local parser, pixel and scene-cache tests cover these paths. Windows desktop pixel comparison
  remains pending; small rasterization differences between CoreGraphics and Direct2D may remain.
- Status: emulated

### TextEdit editing
- Windows (Rainmeter): [TextEdit](https://docs-v5.rainmeter.net/manual/meters/textedit/) supports text selection,
  copy/cut/paste, undo, arrow navigation and scrolling overflow without an ellipsis. ReadOnly fields remain
  selectable, copyable and scrollable; Password prevents copying text to the clipboard. With `DynamicVariables=1`,
  `InitialText` can change until focus; `!TextEdit:Reset` restores it and reopens changes until the next focus.
  The manual's example explicitly excludes changing `InitialText` with `!SetOption`.
- Mac (Deskset): editing uses a separate caret and selection anchor. Command-A/C/X/V/Z supplies the Mac equivalents
  of select all, copy, cut, paste and undo. Shift extends selections with navigation or a click; dragging selects
  text without moving the skin and suppresses `LeftMouseUpAction` on release. `CaretColor` defaults to `FontColor`,
  `PlaceholderFontColor` defaults to `FontColor` at 40 % alpha, and `SelectionColor` defaults to a translucent blue
  highlight; a caret flush with the right edge is kept visible inside the clipped content box. Caret, selection and
  scrolling share the shaped text layout used for drawing.
  Fixed-size fields clip and scroll their contents; multiline scrolling also responds to ScrollByLine and
  ResetScroll. Focus decorations and blinking remain independent of the skin's update interval.
  ReadOnly blocks user text changes, including undo. Password blocks both copy and cut. Pasting applies the
  existing input filter, case and length rules while retaining text outside the selected range.
  Dynamic `InitialText` follows variable and section-variable changes until pointer or bang focus. Dismiss and
  submit do not reopen it; Reset does, even while focused, without changing focus. A skin refresh starts anew.
  `DynamicVariables=0` keeps its initial value until an explicit Reset; `!SetOption InitialText` remains ignored.
- Why: the documented focus/reset lifecycle is shared by pointer and bang input. The manual does not specify
  unchanged defaults after `SetText` or `Clear`: Deskset preserves those explicit edits on ordinary updates,
  replacing them only when the resolved `InitialText` changes while unlocked or Reset is applied.
- Skin impact: input fields can edit in place and reveal overflowing text. Ordinary String meter rendering is
  unchanged. Command-drag retains the existing skin-drag override.
- Status: emulated / partial. The manual does not specify undo grouping/history, character-index units, exact
  navigation shortcuts, wheel steps or single-line paste newline handling. These details are local platform
  choices and have not been compared on a Windows desktop.

### Command routing (Rainmeter 5.0)
- Windows (Rainmeter): the [5.0 command rules](https://www.rainmeter.net/changes-5.0/#bangs-and-command-line-arguments)
  add skin aliases, target-first skin commands, compound group selectors, and omitted selectors in matching section actions.
- Mac (Deskset): `!Skin:Load`, `Unload`, `Toggle` and `Edit` use `!ActivateConfig`, `!DeactivateConfig`,
  `!ToggleConfig` and `!EditSkin` respectively. Toggle loads or unloads a config; the classic `!Toggle` still changes
  visibility. Explicit target-first forms such as `[!Skin:Move "Suite\Clock" 10 20]` and
  `[!Skin:SetVariable "Suite\Clock" Size """(1+1)"""]` use the existing commands. Classic argument order is unchanged;
  magic-quoted values remain literal through direct, queued and group forwarding.
  `Group=a|b` and `Group=a&b` select running skins in load order, including the sending skin once when it matches.
  Mixed OR/AND selectors match nothing. Measure-specific namespace commands can omit their selector in an action
  belonging to a matching measure type, including legacy plugin spellings, when the command payload has a fixed,
  unambiguous argument count. An unrelated section never selects a lone measure automatically.
- Why: one command path preserves the existing lifecycle, value evaluation and cross-skin ordering.
- Skin impact: skins can use target-first commands and compound skin selectors without changing their classic actions.
- Status: emulated. Explicit targets and complete payloads follow the public 5.0 rule; Windows desktop comparison
  remains pending. Combinations that omit both Config and section, payloads that also name an existing measure, and
  Config placement in measure-specific namespaces remain unverified. Use the established
  `!CommandMeasure Measure Arguments Config` form for explicit cross-config measure commands.

---

## 9. Deskset extensions

Options Rainmeter does not have. Their names start with `Mac`: Rainmeter ignores options it does not know, so a skin
that uses them still loads there, only without the effect. The Mac look extensions are described with the areas they
belong to: the system font designs (§2), the light and dark mode variables with `MacOnAppearanceChangeAction` (§3),
and SF Symbols as images with the `MacSymbol…` options (§5). Deskset's own hardware sensor plugin, `Plugin=MacSensors`,
is in plugins.md ("MacSensors (Deskset)"); its weather and sun plugins, `Plugin=MacWeather` and `Plugin=MacSun`, are in
weather.md.

### MacGlass: glass behind a skin or behind a meter
- Windows (Rainmeter): n/a (a Deskset option; Rainmeter ignores it).
- Mac (Deskset): `MacGlass=None|Regular|Clear` (default None, any case) in `[Rainmeter]` puts glass behind the whole
  skin (its width × height); on any meter it puts glass behind the meter's frame (W × H, Padding included).
  `MacGlassCornerRadius=` rounds it (points, default 0, a number or a formula, at most half the shorter side) and
  `MacGlassTint=` tints it (`R,G,B[,A]` or hex, like any color). The glass is behind everything the skin draws, its
  background included: the skin's own glass first, then the meters' in the order they are drawn (later ones in
  front), which is file order except that content of a container comes right after the container's own glass,
  wherever it is written, as its drawing does. Another `MacGlass` value is no glass and is logged once. At most 64
  pieces of glass per skin (the ones drawn later get none, logged once).
- Why: the Mac's glass look (Liquid Glass on macOS 26) has no Rainmeter option.
- Skin impact: none for skins that do not use it.
- Status: Deskset extension

### MacGlass on Shape meters, containers, hidden and transformed meters
- Windows (Rainmeter): n/a.
- Mac (Deskset): on a Shape meter whose first shape (`Shape`) is a `Rectangle`, the glass takes that rectangle
  (from the meter's content origin, after Padding) and its corners: the smaller of RadiusX and RadiusY when they
  differ, square corners when either is 0, as drawn. An `Offset` moves it along; `Rotate`, `Scale` or `Skew`, another
  first shape, and a `Shape` that is missing, cannot be read, is a Combine or is consumed by one (even when a later
  shape is a Rectangle) use the meter's frame. `MacGlassCornerRadius` still wins over the shape's corners. No glass
  for hidden meters, meters of zero width or height, meters inside a hidden container, and meters whose
  `TransformationMatrix` turns, scales or skews them (a matrix that only moves them moves the glass). Content of a
  container (`Container=`) has its glass cut off at the container's frame, a rectangle: the container's pixels do not
  mask the glass the way they mask the content's drawing; glass entirely outside the container is none. A container's
  own `MacGlass` is shown, although the container itself is not drawn: its area is where its content shows. String
  `Angle` and Rotator images turn only what they draw, so the glass stays the meter's frame.
- Why: a piece of glass is a rounded rectangle; it cannot follow a path or a pixel mask.
- Skin impact: put glass behind a Rectangle shape, or give a meter its own `MacGlassCornerRadius`.
- Status: Deskset extension

### MacGlass follows variables, `!SetOption` and redraws
- Windows (Rainmeter): n/a (`[Rainmeter]` options are otherwise fixed: "does not support Dynamic Variables or changes
  using the !SetOption bang, with the exception of custom Context menu items").
- Mac (Deskset): on meters the options are read like any option: with `DynamicVariables=1` at every update of the
  meter, after `!SetOption` at its next update (or `!UpdateMeter`), so glass can be turned on, off or changed while the
  skin runs. The `[Rainmeter]` options are read again at every redraw, with variables and section variables resolved
  (like `ContextTitle`), and `!SetOption Rainmeter MacGlass…` is accepted. A change shows at the next redraw (an
  update, `!Redraw`, `!MoveMeter`…), like `!HideMeter`.
- Why: glass that reacts to the skin (a clicked card, a theme switch) without a refresh.
- Skin impact: none.
- Status: Deskset extension

### How the glass is shown, clicks and FrostedGlass
- Windows (Rainmeter): n/a.
- Mac (Deskset): the glass is part of the skin window, under the skin's drawing (which is transparent wherever the
  skin draws nothing). macOS 26 and later: `NSGlassEffectView` (Liquid Glass) in the chosen style, with the corner
  radius and the tint (macOS keeps a tint subtle; its alpha makes it subtler). macOS 13–15: `NSVisualEffectView`
  blurring what is behind the window (Regular: the popover material, Clear: the HUD material, darker and more
  see-through), rounded with a mask, the tint laid over it at 40 % of its alpha, so the glass leans toward it. Being
  part of the window, the glass follows the window's alpha, fades, level, Spaces and every move exactly (FrostedGlass,
  a separate window, fades in steps). Glass counts as a solid part of the skin: the skin's drawing puts a fill no one
  can see (alpha 1/255) over it, so clicks, drags, hover and mouse actions work on glass even where the skin draws
  nothing; elsewhere, fully transparent pixels still let clicks through. The glass is also part of its meter for the
  mouse: the meter's mouse actions, hover actions, tooltip and cursor work on all of the glass shown for it (a Shape
  with a transparent fill, the corners of the frame around an Ellipse, glass moved by a `TransformationMatrix`, a
  Shape's Rectangle beyond the frame, content's glass up to its container's frame), from the redraw that shows it; a
  Button's `ButtonCommand` and button states still follow only the opaque pixels of its image. With FrostedGlass
  rounded corners, the glass is cut off by the same rounded rectangle. `DESKSET_LEGACY_GLASS=1` shows the macOS 13–15
  glass on macOS 26, to compare the two.
- Why: Liquid Glass exists only on macOS 26; the visual-effect materials are the closest look before it.
- Skin impact: the glass looks different on macOS 13–15 (a frosted blur without Liquid Glass's lensing and shine).
- Status: Deskset extension

### MacGlass where there is no window
- Windows (Rainmeter): n/a.
- Mac (Deskset): real glass shows what is behind a window, so images and previews show a stand-in: a translucent white
  fill (the tint over it; lighter for Clear) and a hairline edge, in the glass's shape and stacking, behind everything
  drawn (a picture of several layers, such as a Skin Studio tile of a run or a selection, draws every stand-in before
  any layer). `--render` draws it for its `--background` (dark or light; a neutral edge that shows on both without
  one), the Skin Studio's canvas for its backdrop; layer and widget thumbnails and the component library use the
  neutral look.
- Why: nothing is behind an image to see through.
- Skin impact: none on the desktop; screenshots made with `--render` do not show real glass.
- Status: Deskset extension
