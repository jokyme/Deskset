import Foundation

/// `[Rainmeter]` section settings (manual: /manual/skins/rainmeter-section/ and its "defaults" page).
///
/// The `[Rainmeter]` section "does not support Dynamic Variables or changes using the !SetOption bang, with the
/// exception of custom Context menu items", so these values are read once when the skin loads.
public struct SkinSettings {
    /// `SyntaxVersion` in `[Rainmeter]` (default 1; Rainmeter 5.0 adds 2).
    public var syntaxVersion = 1
    /// Milliseconds between updates; -1 = update once (on load / refresh). Values below the documented minimum
    /// of 16 are raised to 16 (judgment: `Update=0` too).
    public var update = 1000
    /// Optional invisible update interval from `Update=1000 | Invisible <ms>` (`0` stops updates while invisible;
    /// positive values are raised to at least 16; `nil` when no `Invisible` parameter was specified).
    public var invisibleUpdate: Int?
    /// Negative: measures and meters update only once, when the skin is loaded.
    public var defaultUpdateDivider = 1
    public var dynamicWindowSize = false
    /// Fixed skin width / height; nil when missing or ≤ 0 ("If the setting is missing entirely (none) or set to 0
    /// it has no effect").
    public var skinWidth: Double?
    public var skinHeight: Double?
    /// `DragMargins=L,T,R,B`: non-draggable margins; negative values are measured from the opposite side
    /// (use `Skin.isInDragArea(x:y:)`).
    public var dragMargins = SkinInsets.zero
    /// 0 image, 1 transparent, 2 solid color, 3 scaled image, 4 tiled image.
    public var backgroundMode = 1
    /// Absolute path of `Background=` image.
    public var backgroundImage: String?
    /// General image options of `Background` ("All general image options are valid for Background": ImageCrop,
    /// ImageRotate, ImageFlip, Greyscale, ImageTint…), read from `[Rainmeter]` when the skin loads.
    public var backgroundImageOptions = ImageOptions()
    /// `BackgroundMargins=L,T,R,B`: unscaled edges of the background image for `BackgroundMode=3`, or minimum left/top
    /// size and added right/bottom padding for `BackgroundMode=2`.
    public var backgroundMargins = SkinInsets.zero
    public var solidColor = RGBA.clear
    public var solidColor2: RGBA?
    public var gradientAngle = 0.0
    public var bevelType = 0
    /// `BevelColor` / `BevelColor2` (nil = default light / dark).
    public var bevelColor: RGBA?
    public var bevelColor2: RGBA?
    public var accurateText = false
    public var onRefreshAction = ""
    public var onUpdateAction = ""
    public var onCloseAction = ""
    public var onFocusAction = ""
    public var onUnfocusAction = ""
    /// Run at the end of the first update after the system wakes (see `Skin.systemDidWake()`).
    public var onWakeAction = ""
    /// Run when display metrics change (`OnDisplayMetricsChangeAction`, with legacy alias `OnDisplayMetricsChange`,
    /// see `Skin.displayMetricsDidChange()`).
    public var onDisplayMetricsChange = ""
    /// Run when skin visibility changes (`OnVisibilityChangeAction`, see `Skin.visibilityDidChange(visible:)`).
    public var onVisibilityChangeAction = ""
    /// `AppVersion` in `[Rainmeter]`.
    public var appVersion = ""
    /// `MacOnAppearanceChangeAction` (Deskset extension) as written: run when the Mac switches between light and dark,
    /// the accent color changes or the clock, week or temperature setting does (`Skin.appearanceDidChange()`), its
    /// variables resolved then, so `#MACLABELCOLOR#` in it is the new color. `[!Refresh]` when the option is missing;
    /// empty when it is written empty (nothing runs).
    public var macOnAppearanceChangeAction = Skin.defaultAppearanceChangeAction
    /// `TransitionUpdate` (ms, default 100): update rate while a meter transition runs (Bitmap meters).
    public var transitionUpdate = 100
    /// `ToolTipHidden=1` in `[Rainmeter]`: no tooltips in the whole skin.
    public var toolTipHidden = false
    /// `MouseActionCursor` (default 1) and `MouseActionCursorName`: skin-wide defaults for meters.
    public var mouseActionCursor = true
    public var mouseActionCursorName = ""
    /// `SelectedColor`: overlay color for skins selected in a drag group (nil = app default).
    public var selectedColor: RGBA?
    /// `DragGroup`: drag groups (lowercased).
    public var dragGroups: [String] = []
    /// `Blur` / `BlurRegion`, `BlurRegion2`…: `[Type, TopX, TopY, BottomX, BottomY, Radius?]` (Windows Aero blur).
    /// Read but never drawn: the manual says Aero blur "will not work on Window 8.1 or Windows 10", and Rainmeter 5.0
    /// runs only on Windows 10 and later, so the blur bangs do nothing either (`Skin.noEffectBangs`).
    public var blur = false
    public var blurRegions: [[Double]] = []
    /// Starting values for the per-config window settings (`DefaultWindowX`, `DefaultAlwaysOnTop`, …), keyed by
    /// the setting name without the `Default` prefix (`WindowX`, `WindowY`, `AnchorX`, `AnchorY`, `SavePosition`,
    /// `AlwaysOnTop`, `Draggable`, `SnapEdges`, `StartHidden`, `AlphaValue`, `OnHover`, `FadeDuration`,
    /// `ClickThrough`, `KeepOnScreen`, `AutoSelectScreen`), values as written (variables resolved). The host uses
    /// them only the first time a config is loaded.
    public var windowDefaults: [String: String] = [:]
    /// `ContextTitle` / `ContextAction` pairs (numbered), separators excluded. See `Skin.contextMenuItems()` for the
    /// current values (they are "always dynamic").
    public var contextItems: [(title: String, action: String)] = []
    /// Absolute paths from `LocalFont`, `LocalFont2`… plus the `.ttf` / `.otf` / `.ttc` files of `@Resources/Fonts`
    /// ("automatically loaded").
    public var localFonts: [String] = []
    public var groups: [String] = []

    public init() {}
}

/// The `[Rainmeter]` section, read like any other section (for skin-level mouse actions and options).
public final class RainmeterSection: SkinSection {
    public internal(set) var mouseActions: [MouseEventKind: String] = [:] {
        didSet { if mouseActions != oldValue { skin.noteSnapshotChange() } }
    }

    public override func readOptions() {
        super.readOptions()
        dynamicVariables = false   // not supported in [Rainmeter]
        var actions: [MouseEventKind: String] = [:]
        for kind in MouseEventKind.allCases {
            let a = actionOption(kind.rawValue)
            if !a.trimmingCharacters(in: .whitespaces).isEmpty { actions[kind] = a }
        }
        mouseActions = actions
    }

    /// Like `Meter.effectiveMouseAction(_:)`: nil when undefined or cleared, `""` when disabled.
    public func effectiveMouseAction(_ kind: MouseEventKind) -> String? {
        guard let action = mouseActions[kind] else { return nil }
        switch mouseActionState(kind) {
        case .enabled: return action
        case .disabled: return ""
        case .cleared: return nil
        }
    }
}

/// A variable of a skin and its value (`Skin.runtimeVariables`).
public struct SkinVariable: Equatable, Sendable, CustomStringConvertible {
    /// Lower case.
    public let name: String
    public let value: String

    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }

    public var description: String { "\(name)=\(value)" }
}

/// One loaded skin: sections, variables, the update cycle and bang execution. Drawing is done by the host.
///
/// Update cycle (manual: /manual/skins/ "Update", /manual/measures/ "Order", /manual/meters/ "Order",
/// /manual/skins/rainmeter-section/): measures update in file order (a measure referencing a later one sees its
/// previous value), then meters update and are positioned in file order, then the window size is computed (once,
/// or on every update with `DynamicWindowSize=1`), then `OnRefreshAction` (first update only) and `OnUpdateAction`
/// run "at the very end of the update cycle", then the host redraws. Measures and meters honour `UpdateDivider`
/// (default `DefaultUpdateDivider`); sections with `DynamicVariables=1` re-read their options whenever they update,
/// and `!SetOption` makes a section re-read its options once.
///
/// Bangs: `!UpdateMeter` recomputes the layout lazily (once per action, or as soon as a `[Meter:X]` variable is
/// read). Self-triggering actions are bounded by nesting depth and by a work budget per update / top-level action
/// (`maxBurstWork`), so no skin can hang the app; an action that unloads the skin ends the update.
public final class Skin {
    public let config: String
    public let fileURL: URL
    public let skinsDirectory: URL
    public weak var host: SkinHost?
    public let system: SystemDataSource
    /// Where this skin's work runs and what owns it: its update clock, `!Delay`, the timers of its plugins and meters,
    /// and the results of its background work (docs/skin-threading.md §5.3; see `SkinExecutor`). The main thread
    /// unless the host picks another executor before `load()`. Work already scheduled stays where it was scheduled.
    public var executor: SkinExecutor = MainSkinExecutor.shared
    /// Where the skin's files are read from before the disk (nil: the disk): the Studio's instance of a widget loads the
    /// text its editing session holds in memory. Set before `load()`; also asked by the editor's lookups that read the
    /// files (`definingFiles`, `sharedDefinition`).
    public var sourceProvider: SourceProvider?
    /// Counts the patches that gave this skin object new source text (`patch(sources:)`): anything kept per skin object
    /// that was read from its files (a layer's name, a thumbnail, where a value is used) is out of date once it moves.
    /// Never decreases.
    public internal(set) var sourceGeneration = 0
    /// A patch came while an editor preview showed: the window is sized when the preview ends (`endPreview`), not with
    /// the preview's values.
    var sizeWaitsForPreviewEnd = false
    /// True while a live patch is re-reading changed sections' options from edited source files.
    var isPatchingOptions = false
    /// Asked before each action of the skin's own runs (nil: everything runs). The Studio's instance of a widget runs what
    /// stays inside it and records what would reach outside (`StudioActionPolicy`): the copy on the desktop does that.
    public var actionPolicy: SkinActionPolicy?
    /// Every way the skin's plugins and scripts reach outside it that is not a request to its host (`SideEffects`):
    /// programs they start and signal, files they write, the Mac's audio, media players, key events. Done for real
    /// (`LiveSideEffects.shared`, the default) or only recorded (`RecordingSideEffects`, for a run that must leave the
    /// Mac alone). A policy that brings side effects of its own (`SkinActionPolicy.sideEffects`: the Studio's) takes
    /// precedence over the ones set here. Set before `load()`; read on the skin's owner (plugins that need it on a
    /// background queue take it along from there).
    public var sideEffects: SideEffects {
        get { actionPolicy?.sideEffects ?? assignedSideEffects }
        set { assignedSideEffects = newValue }
    }
    private var assignedSideEffects: SideEffects = LiveSideEffects.shared
    /// Sample data in place of what the measures read (the Studio's instance; nil: live).
    public var measureValues: MeasureValueOverride?
    /// Told of each input the skin took from the person using it — a click, a hover, the wheel, the pointer for
    /// `Plugin=Mouse`, a context menu item, text typed into InputText — and of each bang another widget sent it, after
    /// the skin acted on it, while it is still loaded (an input that refreshed it is not passed on). The Studio replays
    /// them into its own instance of the widget (`replay`), so a page turned or a theme picked on the desktop shows on
    /// the canvas too. On the skin's owner.
    public var inputMirror: ((SkinInput) -> Void)?
    /// What the host's renderer keeps for this skin from frame to frame (the app's `SkinRenderContext`: text layouts,
    /// processed Rotator images, Histogram scratch space). It belongs to the skin rather than to the app so that skins
    /// drawn on threads of their own never share a cache (docs/skin-threading.md §4.3): like everything reachable from
    /// the skin, only its owner touches it (checked in debug builds), and it is released with the skin. The engine never
    /// looks inside.
    public var renderContext: AnyObject? {
        get {
            assertOwned()
            return storedRenderContext
        }
        set {
            assertOwned()
            storedRenderContext = newValue
        }
    }
    private var storedRenderContext: AnyObject?

    public private(set) var measures: [Measure] = []
    public private(set) var meters: [Meter] = []
    public private(set) var rainmeterSection: RainmeterSection?
    public private(set) var settings = SkinSettings()
    public private(set) var metadata: [String: String] = [:]
    public private(set) var document = IniDocument()
    public private(set) var includedFiles: [URL] = []
    /// Where every section and option of `document` was written (for the inspector).
    public private(set) var sources = IniSourceMap()
    /// Number of `!WriteKeyValue` bangs this skin has run: the inspector does not treat such writes as edits.
    public private(set) var keyValueWrites = 0 {
        didSet { noteSnapshotChange() }
    }
    /// Editor previews: the `!SetOption` values (nil: none) and variable values replaced by `preview…`.
    var previewSaved: [String: [String: String?]] = [:]
    var previewSavedVariables: [String: String?] = [:]
    /// Skin size in points (window content size).
    public private(set) var width = 0.0 {
        didSet { if width != oldValue { noteSnapshotChange() } }
    }
    public private(set) var height = 0.0 {
        didSet { if height != oldValue { noteSnapshotChange() } }
    }
    /// Number of completed skin updates since this skin object was loaded.
    public private(set) var updateCount = 0
    /// Updates counted by the skin objects this one replaced on refresh (see `continueCounter(from:)`).
    public private(set) var counterBase = 0
    /// The Calc `Counter`: "The number of update cycles from the time the skin is loaded. This number only resets
    /// when the skin is unloaded and then loaded again - not when the skin is refreshed."
    public var counter: Int { counterBase.addingReportingOverflow(updateCount).partialValue }
    /// Human-readable compatibility notes, shown to users: only things that work differently on the Mac than in
    /// Rainmeter on Windows (Windows-only measures and plugins, unsupported bangs, registry values that do not exist
    /// here…). Mistakes in the skin itself that Rainmeter treats the same way (a missing MeterStyle, an invalid
    /// Container, an unknown bang, measure or meter type) are log lines, not issues.
    public private(set) var issues: [String] = []
    /// False when `[Rainmeter]` specifies an unsupported `SyntaxVersion` (only 1 and 2 are valid).
    public private(set) var isSupportedSyntaxVersion = true
    /// False when `[Rainmeter]` specifies an `AppVersion` newer than `RmskinManifest.compatibleRainmeterVersion`.
    public private(set) var isSupportedAppVersion = true
    /// Set by `!ForceEnableVisibleMode`: when true, the skin uses its normal visible `Update` rate even while hidden.
    public private(set) var forceEnableVisibleMode = false {
        didSet { if forceEnableVisibleMode != oldValue { noteSnapshotChange() } }
    }
    /// Set by `!SetZoomFactor` / `!SetZoomFactorGroup`: overrides `SkinEnvironment.zoomFactor` when non-nil.
    public private(set) var zoomFactorOverride: Double? {
        didSet { if zoomFactorOverride != oldValue { noteSnapshotChange() } }
    }
    /// A Default command takes effect before an asynchronous host acknowledges its saved setting.
    private var followsDefaultZoom = false
    /// Effective zoom factor, including the application's forced default.
    public var effectiveZoomFactor: Double {
        let environment = currentEnvironment()
        let value = environment.forceDefaultZoom || followsDefaultZoom
            ? environment.defaultZoomFactor : zoomFactorOverride ?? environment.zoomFactor
        return value.isFinite ? value.clamped(0.1, 5.0) : 1
    }
    /// Effective update interval in milliseconds (`-1` when stopped, e.g. `Update=-1` or `Invisible 0` while hidden).
    public var effectiveUpdate: Int {
        if !forceEnableVisibleMode, !currentEnvironment().visible, let inv = settings.invisibleUpdate {
            return inv <= 0 ? -1 : max(inv, 16)
        }
        return settings.update
    }
    /// Whether the skin follows the Mac's appearance: it uses one of the appearance variables (`#MACDARKMODE#`…: its
    /// files mention one, or an option, include, bang or script read one), or its `[Rainmeter]` writes a
    /// `MacOnAppearanceChangeAction` of its own that is not empty. Such a skin runs that action when the appearance
    /// changes (`appearanceDidChange()`); the implicit `[!Refresh]` does not reload skins that use no variable.
    public private(set) var usesMacAppearance = false
    /// What loading the files ran into (a missing `@Include` file, an include cycle…): mistakes of the skin's files, not
    /// Mac differences (`SkinFileLoader`'s warnings); the editor says them in plain words.
    public private(set) var loadWarnings: [String] = []

    private var variables: [String: String] = [:] {
        didSet { variablesGeneration &+= 1 }
    }
    /// Counts the changes of the skin's variables (`!SetVariable`, the appearance, a preview) and of its context menu
    /// options (`!SetOption Rainmeter ContextTitle…`): the context menu's titles and actions, which are read with them
    /// on demand, may have changed. Never decreases.
    public private(set) var variablesGeneration = 0
    /// The `[Variables]` definitions as last resolved (at load, and when the appearance changes), and the built-in
    /// values they were resolved with: `refreshAppearanceVariables()` updates the ones built from appearance variables.
    private var definedVariables: [String: String] = [:]
    private var definitionBuiltins: [String: String] = [:]
    private var measureIndex: [String: Measure] = [:]
    private var meterIndex: [String: Meter] = [:]
    private var sectionIndex: [String: IniSection] = [:]
    private var styleValueIndex: [String: [String: String]] = [:]
    private var hoveredMeters: Set<String> = []
    /// The self-handling meter (Button) that took the last `.leftDown`; it gets the matching `.leftUp` wherever the
    /// button is released (see `mouseEvent`).
    private weak var pressedMeter: Meter?
    private var mouseInside = false
    /// Measures that follow the mouse themselves (`Plugin=Mouse`), in file order (see `pointerEvent`).
    private var pointerObservers: [SkinPointerObserver] = []
    /// Buttons pressed on the skin (reported to `pointerEvent`) and not released yet.
    private var pointerButtons: Set<MouseButton> = []
    /// Buttons currently held on the skin (used by `!Mouse:StartCapture` to wait for held buttons to release).
    var heldPointerButtons: Set<MouseButton> { pointerButtons }
    /// Whether `pointerEvent` last saw the pointer over the skin.
    private var pointerInside = false
    /// Measures that also follow the mouse outside the skin window (`Plugin=Slider`), in file order (see
    /// `outsidePointerEvent`).
    private var outsideObservers: [SkinOutsidePointerObserver] = []
    /// Buttons pressed outside the skin window (reported to `outsidePointerEvent`) and not released yet.
    private var outsideButtons: Set<MouseButton> = []
    /// What the measures want from the mouse outside the skin window now; the host watches the mouse elsewhere while it
    /// is not empty. Recomputed after every update, every top-level action and when the skin closes; the host hears
    /// of every change (`SkinHost.skinOutsidePointerNeedsChanged`).
    public private(set) var outsidePointerNeeds = OutsidePointerNeeds() {
        didSet { if outsidePointerNeeds != oldValue { noteSnapshotChange() } }
    }
    /// Where the host puts glass (`MacGlass`, see Glass.swift), as of the last redraw request; the host hears of every
    /// change (`SkinHost.skinGlassRegionsChanged`).
    public private(set) var glassRegions: [GlassRegion] = [] {
        didSet {
            shownGlass = Dictionary(glassRegions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            noteSnapshotChange()
        }
    }
    /// `glassRegions` by id (a meter's name): the mouse lookups ask it for every meter (`Meter.isOnGlass`).
    private var shownGlass: [String: GlassRegion] = [:]

    /// The glass shown behind `meter` now (in `glassRegions`), or nil.
    public func shownGlassRegion(of meter: Meter) -> GlassRegion? {
        shownGlass.isEmpty ? nil : shownGlass[meter.name]
    }
    /// Counts the changes to what the skin's window reads of it between two pieces of work (docs/skin-threading.md
    /// §5.5): where the meters are and whether they are shown, their mouse actions and the state bangs set on them,
    /// tooltips (and the measure values they show), cursors, a Shape's shapes, a Button's image and state, the glass,
    /// the size, the compatibility notes, the mouse wanted outside the window, `!WriteKeyValue` writes and what loading
    /// read. The host builds the skin's snapshot again only when it moved (`SkinHost.skinDidFinishWork`). Never
    /// decreases.
    public private(set) var snapshotGeneration = 0

    /// What the window reads of the skin may have changed (see `snapshotGeneration`).
    func noteSnapshotChange() { snapshotGeneration &+= 1 }

    /// The last hit map built (`makeHitMap`) shows measure values in tooltips: they may change with any piece of work.
    var hitMapReadsMeasures = false

    /// Nesting of the entry points that do work (`beginWork` / `endWork`): an update, an action or bang from outside,
    /// a mouse entry, a preview, work that comes back to the skin (`async`, `SkinHop`, `!Delay`)…
    private var workDepth = 0

    /// Local background jobs (`Skin.startBackground` excluding remote network requests) started on this executor and
    /// not yet delivered back to it. Read and updated on the skin's own executor only.
    public internal(set) var pendingLocalBackgroundWork = 0

    /// Whether background work that reaches remote network endpoints (`!BackgroundJob.isLocal`, such as HTTP/HTTPS
    /// `WebParser` transfers and `PingPlugin` probes) may start. Off-screen previews disable this so browsing unloaded
    /// skins reads only local files.
    public var allowsRemoteBackgroundWork = true

    /// Called when an entry point starts; pair it with `endWork` (in a `defer`).
    @inline(__always)
    func beginWork() {
        workDepth += 1
        if workDepth == 1 { host?.skinWillBeginWork(self) }
    }

    /// Called when an entry point ends: when it was the outermost one, the piece of work is over and the host hears of
    /// it (`SkinHost.skinDidFinishWork`), whatever it did.
    func endWork() {
        workDepth -= 1
        guard workDepth == 0 else { return }
        // Tooltips that show measure values are as current as the snapshot built now.
        if hitMapReadsMeasures { noteSnapshotChange() }
        host?.skinDidFinishWork(self)
    }

    /// Runs `body` as a piece of work (see `beginWork`).
    func work<T>(_ body: () throws -> T) rethrows -> T {
        beginWork()
        defer { endWork() }
        return try body()
    }

    private var sizeComputed = false
    private var issueSet: Set<String> = []
    private var loggedOnce: Set<String> = []

    /// Where the skin reads the time: the wall clock, a monotonic clock and the local time zone (see `SkinClock`).
    /// The system's own unless the host gives the skin another before `load()` (`Deskset --render --clock`, tests).
    public var skinClock = SkinClock.live
    /// The monotonic part of `skinClock`, in seconds (Net measures compute bytes per second from it; plugins time
    /// with it). Tests and the editor's component thumbnails (sample readings on a clock of their own) replace it.
    public var clock: () -> TimeInterval {
        get { skinClock.uptime }
        set { skinClock.uptime = newValue }
    }
    /// Where the skin takes its random numbers (see `SkinRandom`): the system's generator unless the host gives the
    /// skin a seeded one before `load()` (`Deskset --render --seed`, tests).
    public var random = SkinRandom.live()
    /// The user's locale (`SkinEnvironment.locale`): the host's, read once per load. The live one
    /// (`Locale.autoupdatingCurrent`) follows the Mac's settings by itself.
    public var locale: Locale {
        if let loadedLocale { return loadedLocale }
        let value = currentEnvironment().locale
        loadedLocale = value
        return value
    }
    private var loadedLocale: Locale?

    /// Host facts for the dynamic built-in variables; fetched lazily and invalidated at every update and every
    /// top-level action, so `#CURRENTCONFIGX#` etc. are current without querying the host on every lookup.
    private var environmentCache = SkinEnvironment()
    private var environmentValid = false

    /// Incremented by `close()`: pending `!Delay` continuations of an older generation are dropped.
    private var generation = 0
    private var closed = false
    public enum VisibilityState: Equatable, Sendable {
        case visible
        case covered
        case hidden
    }

    private var pendingWakeAction = false
    private var pendingDisplayMetricsAction = false
    private var lastVisibilityState: VisibilityState?
    private var pendingInitialHidden = false
    private var hadInvisiblePhase = false
    private var lastTickUptime: Double?
    public var canRunVisibilityUpdate: Bool { actionContext.updateDepth == 0 }
    /// `!UpdateMeter` / `!UpdateMeterGroup` ran: meter frames are recomputed once, lazily (see `layoutIfPending`).
    private var layoutPending = false
    /// `!Delay` continuations waiting to run, by number; `close()` cancels them.
    private var pendingDelays: [Int: SkinScheduledWork] = [:]
    private var lastDelayID = 0

    /// Every branch of a single update or action charges the same budget, including after an asynchronous bang.
    private final class BurstBudget {
        var used = 0
    }

    private struct ActionContext {
        var depth = 0
        var updateDepth = 0
        var budget = BurstBudget()
        var mouse: MouseContext?
        var textEdit: TextEditInputContext?
    }
    private var actionContext = ActionContext()

    private func beginBurstIfNeeded() {
        guard !inActionSequence, actionContext.depth == 0, actionContext.updateDepth == 0 else { return }
        if isKnownUniquelyReferenced(&actionContext.budget) {
            actionContext.budget.used = 0
        } else {
            // A suspended sequence still owns the previous budget.
            actionContext.budget = BurstBudget()
        }
    }

    /// Allocated only when a sequence actually waits. Independent children of a bang (e.g. !UpdateMeasureGroup)
    /// each finish their own actions; their caller resumes after the last child. Everything runs on the skin's executor.
    private final class HostBangWait {
        var outstanding = 0
        var parent: HostBangWait?
        var resume: ((Skin) -> HostBangWait?)?

        func finishOne(on skin: Skin) {
            outstanding -= 1
            guard outstanding == 0, !skin.closed else { return }
            let next = resume?(skin)
            resume = nil
            if let next {
                next.parent = parent
            } else {
                parent?.finishOne(on: skin)
            }
        }
    }

    private var hostWait: HostBangWait?
    private var inActionSequence = false
    private var pendingHostSuspensions = 0
    var isWaitingForHost: Bool { (hostWait?.outstanding ?? 0) > 0 }

    private func addHostWait() -> HostBangWait {
        let wait = hostWait ?? HostBangWait()
        wait.outstanding += 1
        hostWait = wait
        return wait
    }

    private func collectHostWaits(_ body: () -> Void) -> HostBangWait? {
        let outer = hostWait
        let nested = inActionSequence
        hostWait = nil
        inActionSequence = true
        defer {
            inActionSequence = nested
            hostWait = outer
        }
        body()
        return isWaitingForHost ? hostWait : nil
    }

    /// A parsed action or a Lua bang queue. Only an enclosing action depends on this sequence; a later callback
    /// in the same update starts a sequence of its own.
    func withActionSequence(_ body: () -> Void) {
        beginBurstIfNeeded()
        if let child = collectHostWaits(body), inActionSequence {
            child.parent = addHostWait()
        }
    }

    /// The rest of this sequence runs with the same input, nesting and budget, even if other inputs arrive first.
    func afterHostBang(_ body: @escaping (Skin) -> Void) {
        let context = actionContext
        hostWait?.resume = { skin in
            let saved = skin.actionContext
            skin.actionContext = context
            defer { skin.actionContext = saved }
            return skin.collectHostWaits { body(skin) }
        }
    }

    /// Maximum nesting of actions triggering actions (`!UpdateMeasure` → IfConditionMode action → …) and of
    /// `!Update` inside an update, so self-triggering skins cannot recurse forever.
    static let maxActionDepth = 16
    static let maxUpdateDepth = 2
    /// The depth limit alone does not bound fan-out: with N meters that each have
    /// `OnUpdateAction=[!UpdateMeter *]` the work grows like N^depth (3 meters: 43 million meter updates). Every
    /// burst of work started by one update or one top-level action gets this budget; once it is spent, further
    /// actions of that burst are skipped (logged once).
    static let maxBurstWork = 20_000
    /// `!Delay` continuations waiting to run.
    static let maxPendingDelays = 256
    /// Bound on distinct `logOnce` messages and on `issues`.
    static let maxDistinctMessages = 500

    /// Config name with `\` separators, e.g. `Deskset\Clock`.
    public init(config: String, fileURL: URL, skinsDirectory: URL, system: SystemDataSource, host: SkinHost?) {
        self.config = config
        self.fileURL = fileURL
        self.skinsDirectory = skinsDirectory
        self.system = system
        self.host = host
    }

    /// A skin dropped without `close()` (a dry run, a thumbnail): its pending `!Delay` continuations would find it gone
    /// anyway; cancelled, they let go of the section and actions they hold now instead of when they are due.
    deinit {
        for work in pendingDelays.values { work.cancel() }
    }

    /// The host calls this on a refresh (`!Refresh`, "Refresh skin"), before the first update of the new skin
    /// object, so the Calc `Counter` continues instead of starting again from 0.
    public func continueCounter(from previous: Skin) {
        continueCounter(at: previous.counter)
    }

    /// `continueCounter(from:)` with the counter the replaced skin had when it closed, as its host kept it (a skin on
    /// another thread is not read directly).
    public func continueCounter(at counter: Int) {
        counterBase = counter
    }

    /// Before the first update of a new instance of a widget that mirrors one already running (the Studio's own
    /// instance, opened on the widget on the desktop): the first update computes the Calc `Counter` the running one's
    /// last update computed, so both show the same; after it, `counter` is the running one's.
    public func mirrorCounter(of running: Skin) {
        counterBase = max(running.counter, 1) - 1
    }

    public var rootConfig: String {
        String(config.split(separator: "\\").first ?? Substring(config))
    }

    public var directory: URL { fileURL.deletingLastPathComponent() }
    public var rootConfigDirectory: URL { skinsDirectory.appendingPathComponent(rootConfig, isDirectory: true) }
    public var resourcesDirectory: URL { rootConfigDirectory.appendingPathComponent("@Resources", isDirectory: true) }

    // MARK: Loading

    /// Groups from this config's Rainmeter.ini section join the groups declared by the skin itself.
    /// The host applies these after loading and before the first update (and thus OnRefreshAction).
    /// https://docs.rainmeter.net/manual/groups/
    public func applyConfigGroups(group: String?, dragGroup: String?) {
        assertOwned()
        func joined(_ original: [String], _ additional: String?) -> [String] {
            var result = original
            for value in OptionValue.list(additional ?? "") where !result.contains(where: {
                $0.caseInsensitiveCompare(value) == .orderedSame
            }) { result.append(value) }
            return result
        }
        settings.groups = joined(settings.groups, group)
        settings.dragGroups = joined(settings.dragGroups, dragGroup).map { $0.lowercased() }
        noteSnapshotChange()
    }

    public func load() throws {
        assertOwned()
        beginWork()
        defer {
            // What loading read (settings, metadata, files, the sections' options) is new to the snapshot.
            noteSnapshotChange()
            endWork()
        }
        environmentValid = false
        loadedLocale = nil
        isSupportedSyntaxVersion = true
        isSupportedAppVersion = true
        forceEnableVisibleMode = false
        zoomFactorOverride = nil
        followsDefaultZoom = false
        pendingDisplayMetricsAction = false
        lastVisibilityState = nil
        pendingInitialHidden = false
        hadInvisiblePhase = false
        lastTickUptime = nil
        let builtins = builtInVariables()
        var includesAppearance = false
        let loaded = try SkinFileLoader.load(url: fileURL, sources: sourceProvider) { raw, readSoFar in
            let table = builtins.merging(readSoFar) { _, new in new }
            return VariableResolver(variableLookup: { name in
                let key = name.lowercased()
                // The appearance variables are the Mac's here too, as in options: a skin's own `MACAPPEARANCE=Light`
                // (a fallback for Windows) must not choose the theme file.
                if BuiltInVariables.isMacAppearanceKey(key) {
                    includesAppearance = true
                    return builtins[key]
                }
                return table[key]
            }, dollarLookup: { [unowned self] name in
                self.skinOrDisplayVariable(name)
            }).resolve(raw)
        }
        // An action the skin writes itself runs whatever the skin uses (it may follow the appearance through SysColor
        // or a script); only the implicit [!Refresh] waits for an appearance variable.
        let ownAction = loaded.document.section(named: "Rainmeter")?.value(forKey: "MacOnAppearanceChangeAction")
        usesMacAppearance = includesAppearance
            || !(ownAction?.trimmingCharacters(in: .whitespaces).isEmpty ?? true)
            || loaded.document.sections.contains { section in
                section.entries.contains { SkinAppearance.mentioned(in: $0.value) }
            }
        document = loaded.document
        includedFiles = loaded.includedFiles
        sources = loaded.sources
        loadWarnings = loaded.warnings
        for w in loaded.warnings { log(w, level: .warning) }

        sectionIndex = [:]
        styleValueIndex = [:]
        for section in document.sections {
            let key = section.name.lowercased()
            if sectionIndex[key] == nil { sectionIndex[key] = section }
        }

        variables = VariableResolver.resolveDefinitions(document.section(named: "Variables")?.entries ?? [],
                                                        builtins: builtins,
                                                        dollarLookup: { [unowned self] name in
                                                            self.skinOrDisplayVariable(name)
                                                        })
        definedVariables = variables
        definitionBuiltins = builtins
        metadata = [:]
        for e in document.section(named: "Metadata")?.entries ?? [] { metadata[e.key] = e.value }

        measures = []
        meters = []
        measureIndex = [:]
        meterIndex = [:]
        let root = RainmeterSection(name: "Rainmeter", section: document.section(named: "Rainmeter")
                                    ?? IniSection(name: "Rainmeter"), skin: self)
        rainmeterSection = root
        // The current load's syntax controls parent and plugin names before their classes are selected.
        // Reset first so a refresh from version 2 to the default does not retain its resolution rules.
        settings.syntaxVersion = 1
        settings.syntaxVersion = readSyntaxVersion(root)
        for section in document.sections {
            let lower = section.name.lowercased()
            if lower == "rainmeter" || lower == "metadata" || lower == "variables" { continue }
            if measureIndex[lower] != nil || meterIndex[lower] != nil { continue }
            if let measureType = section.value(forKey: "Measure") {
                let m = makeMeasure(section, type: resolve(measureType, in: nil, sectionVariables: false))
                measures.append(m)
                measureIndex[lower] = m
            } else if let meterType = section.value(forKey: "Meter") {
                let m = makeMeter(section, type: resolve(meterType, in: nil, sectionVariables: false))
                meters.append(m)
                meterIndex[lower] = m
            }
        }
        pointerObservers = measures.compactMap { $0 as? SkinPointerObserver }
        outsideObservers = measures.compactMap { $0 as? SkinOutsidePointerObserver }

        readSettings(root)
        guard isSupportedSyntaxVersion && isSupportedAppVersion else {
            measures = []
            meters = []
            measureIndex = [:]
            meterIndex = [:]
            pointerObservers = []
            outsideObservers = []
            optionsLoaded = true
            return
        }
        optionsLoaded = false
        meterFramesReady = false
        root.readOptionsIfNeeded()
        for m in measures { m.readOptionsIfNeeded() }
        // A meter may already have been read by a provisional layout (`ensureMeterGeometry`, asked for by a script's
        // main chunk or a dynamic `[Meter:X]` while the options above were read): not read twice.
        for m in meters where m.needsOptionRead { m.readOptionsIfNeeded() }
        optionsLoaded = true
        // Section variables in sections without DynamicVariables are resolved when the first update reads them
        // again (see `SkinSection.readOptionsIfNeeded`); other sections keep their load-time read.
        for m in measures where m.mentionsSectionVariables && !m.dynamicVariables { m.needsOptionRead = true }
        for m in meters where m.mentionsSectionVariables && !m.dynamicVariables { m.needsOptionRead = true }
    }

    /// True once the load-time read of every section's options is done: later reads resolve section variables.
    private(set) var optionsLoaded = false

    /// Whether `text` contains a section variable naming one of this skin's measures or meters: `[Name]`,
    /// `[Name:…]` or `[&Name…]` (escapes such as `[*Name*]`, variables `[#Var]` and character references do not
    /// count). Only called for option values with a `[`, while options are read.
    func mentionsSectionVariable(_ text: String) -> Bool {
        var rest = Substring(text)
        var steps = 0
        while let open = rest.firstIndex(of: "["), steps < 256 {
            steps += 1
            let afterOpen = rest.index(after: open)
            guard let close = rest[afterOpen...].firstIndex(where: { $0 == "]" || $0 == "[" }) else { return false }
            if rest[close] == "]" {
                var name = rest[afterOpen..<close]
                if name.hasPrefix("&") { name = name.dropFirst() }
                if let colon = name.firstIndex(of: ":") { name = name[..<colon] }
                let key = name.trimmingCharacters(in: .whitespaces).lowercased()
                if key.hasPrefix("$"), !key.hasPrefix("$*"),
                   skinOrDisplayNumericEntry(key) != nil || skinOrDisplayStringValue(key) != nil {
                    return true
                }
                if !key.isEmpty, measureIndex[key] != nil || meterIndex[key] != nil { return true }
                rest = rest[rest.index(after: close)...]
            } else {
                rest = rest[close...]
            }
        }
        return false
    }

    private func readSyntaxVersion(_ s: RainmeterSection) -> Int {
        if let rawSyntax = s.option("SyntaxVersion")?.trimmingCharacters(in: .whitespaces), !rawSyntax.isEmpty {
            let parsed: Int?
            if let exact = Int(rawSyntax) {
                parsed = exact
            } else if rawSyntax.hasPrefix("("),
                      let value = Formula.withLookup({ self.formulaValue(of: $0, from: s) },
                                                     { OptionValue.number(rawSyntax) }),
                      value.isFinite, value.rounded(.towardZero) == value {
                parsed = Int(exactly: value)
            } else {
                parsed = nil
            }
            if let v = parsed, v == 1 || v == 2 {
                return v
            } else {
                isSupportedSyntaxVersion = false
                log("[Rainmeter] Unsupported SyntaxVersion=\(rawSyntax)", level: .error)
                addIssue("SyntaxVersion=\(rawSyntax) is not supported")
            }
        }
        return 1
    }

    private func readSettings(_ s: RainmeterSection) {
        var st = SkinSettings()
        st.syntaxVersion = settings.syntaxVersion
        let parsedUpdate = parseUpdateOption(s.option("Update"), in: s)
        st.update = parsedUpdate.update
        st.invisibleUpdate = parsedUpdate.invisibleUpdate
        if let mode = s.option("UpdateMode")?.trimmingCharacters(in: .whitespaces), !mode.isEmpty {
            logOnce("[Rainmeter] UpdateMode is deprecated and ignored", level: .warning)
        }
        st.defaultUpdateDivider = s.int("DefaultUpdateDivider", 1)
        settings.defaultUpdateDivider = st.defaultUpdateDivider
        st.dynamicWindowSize = s.bool("DynamicWindowSize", false)
        st.skinWidth = s.optionalDouble("SkinWidth").flatMap { $0.isFinite && $0 > 0 ? min($0, Skin.maxSide) : nil }
        st.skinHeight = s.optionalDouble("SkinHeight").flatMap { $0.isFinite && $0 > 0 ? min($0, Skin.maxSide) : nil }
        st.dragMargins = insets(s.string("DragMargins"))
        let background = s.string("Background").trimmingCharacters(in: .whitespaces)
        // `sf:` alone names no symbol: no background, as for an empty name (`ImageOptions.filePath`).
        st.backgroundImage = background.isEmpty || MacSymbol.symbolName(in: background)?.isEmpty == true ? nil
            : MacSymbol.path(for: background, style: MacSymbol.Style.read(from: s)) ?? imageFilePath(background, imagePath: "")
        // Manual default is 1 (transparent). Judgment: a skin that sets Background= without BackgroundMode shows the
        // image (mode 0) — otherwise the Background option would have no effect at all.
        st.backgroundMode = s.int("BackgroundMode", st.backgroundImage == nil ? 1 : 0)
        st.backgroundMargins = insets(s.string("BackgroundMargins"))
        st.backgroundImageOptions = ImageOptions.read(from: s)
        st.solidColor = s.color("SolidColor", RGBA(r: 128, g: 128, b: 128, a: 255))
        st.solidColor2 = s.option("SolidColor2").flatMap(OptionValue.color)
        st.gradientAngle = s.double("GradientAngle", 0)
        st.bevelType = s.int("BevelType", 0)
        st.bevelColor = s.option("BevelColor").flatMap(OptionValue.color)
        st.bevelColor2 = s.option("BevelColor2").flatMap(OptionValue.color)
        st.accurateText = st.syntaxVersion >= 2 ? true : s.bool("AccurateText", false)
        st.onRefreshAction = s.actionOption("OnRefreshAction")
        st.onUpdateAction = s.actionOption("OnUpdateAction")
        st.onCloseAction = s.actionOption("OnCloseAction")
        st.onFocusAction = s.actionOption("OnFocusAction")
        st.onUnfocusAction = s.actionOption("OnUnfocusAction")
        st.onWakeAction = s.actionOption("OnWakeAction")
        let metricsAction = s.actionOption("OnDisplayMetricsChangeAction")
        st.onDisplayMetricsChange = metricsAction.isEmpty ? s.actionOption("OnDisplayMetricsChange") : metricsAction
        st.onVisibilityChangeAction = s.actionOption("OnVisibilityChangeAction")
        st.appVersion = s.string("AppVersion").trimmingCharacters(in: .whitespaces)
        if !st.appVersion.isEmpty, RmskinManifest.requiresNewerRainmeter(st.appVersion) {
            isSupportedAppVersion = false
            log("[Rainmeter] Unsupported AppVersion=\(st.appVersion)", level: .error)
            addIssue("AppVersion=\(st.appVersion) requires a newer version of Rainmeter")
        }
        // Kept as written: resolved when it runs (`appearanceDidChange()`), with the appearance of that moment.
        if let raw = s.rawOption("MacOnAppearanceChangeAction") { st.macOnAppearanceChangeAction = raw }
        st.transitionUpdate = min(max(s.int("TransitionUpdate", 100), 16), 86_400_000)
        st.toolTipHidden = s.bool("ToolTipHidden", false)
        st.mouseActionCursor = s.bool("MouseActionCursor", true)
        st.mouseActionCursorName = s.string("MouseActionCursorName").trimmingCharacters(in: .whitespaces)
        st.selectedColor = s.option("SelectedColor").flatMap(OptionValue.color)
        st.dragGroups = OptionValue.list(s.string("DragGroup")).map { $0.lowercased() }
        st.blur = s.bool("Blur", false)
        st.blurRegions = s.numberedOptions("BlurRegion", limit: 100).map { OptionValue.numbers($0.value) }
            .filter { !$0.isEmpty }
        for name in ["WindowX", "WindowY", "AnchorX", "AnchorY", "SavePosition", "AlwaysOnTop", "Draggable",
                     "SnapEdges", "StartHidden", "AlphaValue", "OnHover", "FadeDuration", "ClickThrough",
                     "KeepOnScreen", "AutoSelectScreen"] {
            if let v = s.option("Default" + name)?.trimmingCharacters(in: .whitespaces), !v.isEmpty {
                st.windowDefaults[name] = v
            }
        }
        st.localFonts = s.numberedOptions("LocalFont", limit: 100).map { absolutePath($0.value) }
        st.localFonts += resourceFonts().filter { !st.localFonts.contains($0) }
        st.groups = OptionValue.list(s.string("Group"))
        settings = st
        settings.contextItems = contextMenuItems().filter { !$0.isSeparator }.map { ($0.title, $0.action) }
        noteMissingBackgroundSymbol()
    }

    private func parseUpdateOption(_ raw: String?, in section: SkinSection) -> (update: Int, invisibleUpdate: Int?) {
        guard let raw = raw?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return (1000, nil) }
        return Formula.withLookup({ self.formulaValue(of: $0, from: section) }) {
            func boundedInt(_ text: String) -> Int? {
                guard let d = OptionValue.number(text), d.isFinite, abs(d) < Double(Int.max / 2) else { return nil }
                return Int(d)
            }
            let parts = raw.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            let visibleText = parts[0].trimmingCharacters(in: .whitespaces)
            let rawVisible = visibleText.isEmpty ? 1000 : (boundedInt(visibleText) ?? 1000)
            let visibleUpdate = rawVisible < 0 ? -1 : max(rawVisible, 16)
            var invisibleUpdate: Int?
            if parts.count > 1 {
                let second = parts[1].trimmingCharacters(in: .whitespaces)
                if second.lowercased().hasPrefix("invisible") {
                    var arg = second.dropFirst("invisible".count).trimmingCharacters(in: .whitespaces)
                    if arg.hasPrefix("=") || arg.hasPrefix(":") {
                        arg = arg.dropFirst().trimmingCharacters(in: .whitespaces)
                    }
                    if let inv = boundedInt(arg) {
                        invisibleUpdate = inv <= 0 ? 0 : max(inv, 16)
                    }
                }
            }
            return (visibleUpdate, invisibleUpdate)
        }
    }

    /// `L,T,R,B` (missing values 0).
    private func insets(_ text: String) -> SkinInsets {
        let v = OptionValue.numbers(text).map { $0.clamped(-1e6, 1e6) }
        func at(_ i: Int) -> Double { i < v.count ? v[i] : 0 }
        return SkinInsets(left: at(0), top: at(1), right: at(2), bottom: at(3))
    }

    /// Fonts in `@Resources/Fonts` ("TrueType (.ttf) or OpenType (.otf) fonts … are automatically loaded"), and
    /// their collections (`.ttc`, `.otc`), which the installer copies there too. Hidden files are skipped (macOS
    /// AppleDouble `._Name.ttf` files next to fonts copied from FAT / exFAT or network volumes are not fonts), as the
    /// app's own folder scan (`Fonts.fontFiles`) does.
    private func resourceFonts() -> [String] {
        let folder = resourcesDirectory.appendingPathComponent("Fonts", isDirectory: true)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return [] }
        return names.filter {
            !$0.hasPrefix(".") && RmskinPlainArchive.fontExtensions.contains(($0 as NSString).pathExtension.lowercased())
        }
            .sorted()
            .prefix(256)
            .map { folder.appendingPathComponent($0).path }
    }

    /// Plugin and measure names (lowercased, without folder / `.dll`) that the Deskset app implements and registers
    /// with `MeasureRegistry` at startup (`AudioPlugins`, `MediaUIPlugins`): they need AppKit, Core Audio, CoreWLAN…,
    /// which DesksetCore does not link. In the app (and in `--render` / `--self-test`) they are always registered, so
    /// the fallback below never sees them; only a core-only context (`DesksetSelfTest` loading skins without the app)
    /// reaches it, so the generic "Windows plugin" compatibility note would be misleading.
    /// Keep in step with the app's registrations (`AppWiringTests` checks equality).
    public static let appProvidedMeasures: Set<String> = [
        "nowplaying", "wifistatus", "mediakey", "itunesplugin", "itunes", "webnowplaying", "inputtext",
        "frostedglass", "chameleon", "isfullscreen", "getactivetitle", "syscolor", "audiolevel", "audio",
        "win7audioplugin", "win7audio", "appvolume",
    ]

    /// Measures that support both `Measure=Name` and legacy `Measure=Plugin` + `Plugin=Name[.dll]` forms.
    static let formerPluginMeasures: Set<String> = [
        "sysinfo", "process", "webparser", "recyclemanager", "mediakey", "nowplaying", "wifistatus",
        "actiontimer", "advancedcpu", "audio", "win7audio", "win7audioplugin", "audiolevel", "coretemp",
        "dragdrop", "drag&drop", "fileview", "folderinfo", "inputtext", "itunes", "itunesplugin",
        "mouse", "perfmon", "perfmonplugin", "ping", "pingplugin", "power", "powerplugin", "quote",
        "quoteplugin", "resmon", "runcommand", "speedfan", "speedfanplugin", "usagemonitor",
        "windowmessage", "windowmessageplugin",
    ]

    /// Every `Measure=` type the manual documents (/manual/measures/), including the Memory / Net variants. A type
    /// outside this list is a mistake in the skin (Rainmeter cannot load it either): logged, not listed as a
    /// compatibility issue.
    public static let documentedMeasureTypes: Set<String> = [
        "actiontimer", "advancedcpu", "audio", "audiolevel", "calc", "coretemp", "cpu", "dragdrop",
        "fileview", "folderinfo", "freediskspace", "inputtext", "itunes", "loop", "mediakey", "memory",
        "mouse", "netin", "netout", "nettotal", "nowplaying", "perfmon", "physicalmemory", "ping",
        "plugin", "power", "process", "quote", "recyclemanager", "registry", "resmon", "runcommand",
        "script", "speedfan", "string", "swapmemory", "sysinfo", "time", "uptime", "usagemonitor",
        "webparser", "wifistatus", "windowmessage",
    ]

    /// Every `Meter=` type the manual documents (/manual/meters/).
    static let documentedMeterTypes: Set<String> = [
        "string", "image", "bar", "line", "histogram", "roundline", "rotator", "shape", "button", "bitmap",
        "svg", "textedit",
    ]

    private func makeMeasure(_ section: IniSection, type rawType: String) -> Measure {
        let type = rawType.trimmingCharacters(in: .whitespaces).lowercased()
        let isPlugin = type == "plugin"
        let plugin: String
        if isPlugin {
            // Plugin is inheritable even though Measure is not. Resolve it before choosing the class, using the
            // normal own-option / later-parent precedence and the child's variable context. Types stay fixed until
            // refresh: section variables and later dynamic option changes do not replace a measure's class.
            let optionScope = SkinSection(name: section.name, section: section, skin: self)
            optionScope.styles = OptionValue.list(resolve(section.value(forKey: "@Inherit") ?? "",
                                                         in: optionScope, sectionVariables: false))
            plugin = resolve(optionScope.rawOption("Plugin") ?? "", in: optionScope, sectionVariables: false)
        } else {
            plugin = ""
        }
        // For `Measure=Plugin` the type is the plugin name (`Plugins\WebParser.dll` → `webparser`), so WebParser
        // child measures find a parent written in the plugin form.
        let effectiveType = isPlugin ? pluginName(plugin) : type
        let isFormerPlugin = Skin.formerPluginMeasures.contains(effectiveType)
        Skin.registerBuiltInExtensions()
        // Extensions registered outside Engine/ come first. A former plugin is found whichever way it was
        // registered (as `Plugin=` or as `Measure=`) and whichever form the skin uses.
        var registered = isPlugin ? MeasureRegistry.plugin(named: plugin) : MeasureRegistry.measure(named: type)
        if registered == nil, isFormerPlugin {
            registered = isPlugin ? MeasureRegistry.measure(named: effectiveType)
                : MeasureRegistry.plugin(named: effectiveType)
        }
        // Built-in measure classes: every `Measure=` type, but for `Measure=Plugin` only the former plugins and
        // the plugins the engine implements itself (so `Plugin=Calc` is not a Calc measure).
        let builtIn = !isPlugin || isFormerPlugin || effectiveType == "powerplugin" || effectiveType == "power" ? effectiveType : ""
        let cls: Measure.Type
        var invalidType = false
        switch builtIn {
        case _ where registered != nil: cls = registered ?? UnsupportedMeasure.self
        case "calc": cls = CalcMeasure.self
        case "time": cls = TimeMeasure.self
        case "uptime": cls = UptimeMeasure.self
        case "cpu": cls = CPUMeasure.self
        case "memory", "physicalmemory", "swapmemory": cls = MemoryMeasure.self
        case "netin", "netout", "nettotal": cls = NetMeasure.self
        case "freediskspace": cls = FreeDiskSpaceMeasure.self
        case "loop": cls = LoopMeasure.self
        case "string": cls = StringMeasure.self
        case "process": cls = ProcessMeasure.self
        case "sysinfo": cls = SysInfoMeasure.self
        case "webparser": cls = WebParserMeasure.self
        case "power", "powerplugin": cls = PowerPluginMeasure.self
        case "registry": cls = RegistryMeasure.self
        case "script":
            cls = UnsupportedMeasure.self
            addIssue("Lua scripts (Measure=Script) are not supported yet")
        default:
            cls = UnsupportedMeasure.self
            if isPlugin {
                if effectiveType.isEmpty {
                    invalidType = true
                    log("[\(section.name)] Measure=Plugin without a Plugin option", level: .warning)
                } else if Skin.appProvidedMeasures.contains(effectiveType) {
                    addIssue("Plugin \"\(plugin)\" is provided by the Deskset app and is not available here")
                } else {
                    addIssue("Plugin \"\(plugin)\" is a Windows plugin and is not supported")
                }
            } else if Skin.appProvidedMeasures.contains(type), Skin.documentedMeasureTypes.contains(type) {
                addIssue("Measure=\(rawType) is provided by the Deskset app and is not available here")
            } else if Skin.documentedMeasureTypes.contains(type) {
                addIssue("Measure=\(rawType) is not supported")
            } else {
                // Not a Rainmeter measure type at all (a typo): the skin is broken on Windows too.
                invalidType = true
                log("[\(section.name)] Measure=\(rawType) is not a valid measure type", level: .warning)
            }
        }
        let measure = cls.init(name: section.name, section: section, skin: self, type: effectiveType)
        if invalidType { (measure as? UnsupportedMeasure)?.isMacDifference = false }
        return measure
    }

    private func pluginName(_ raw: String) -> String {
        var name = raw.replacingOccurrences(of: "\\", with: "/")
        if let slash = name.lastIndex(of: "/") { name = String(name[name.index(after: slash)...]) }
        if name.lowercased().hasSuffix(".dll") { name = String(name.dropLast(4)) }
        return name.trimmingCharacters(in: .whitespaces).lowercased()
    }

    private func makeMeter(_ section: IniSection, type rawType: String) -> Meter {
        let type = rawType.trimmingCharacters(in: .whitespaces).lowercased()
        let cls: Meter.Type
        switch type {
        case "string": cls = StringMeter.self
        case "image": cls = ImageMeter.self
        case "bar": cls = BarMeter.self
        case "line": cls = LineMeter.self
        case "histogram": cls = HistogramMeter.self
        case "roundline": cls = RoundlineMeter.self
        case "rotator": cls = RotatorMeter.self
        case "shape": cls = ShapeMeter.self
        case "button": cls = ButtonMeter.self
        case "bitmap": cls = BitmapMeter.self
        case "svg": cls = SVGMeter.self
        case "textedit": cls = TextEditMeter.self
        default:
            cls = UnsupportedMeter.self
            if Skin.documentedMeterTypes.contains(type) {
                addIssue("Meter=\(rawType) is not supported")
            } else {
                // Not a Rainmeter meter type (a typo): an authoring error, broken on Windows too.
                log("[\(section.name)] Meter=\(rawType) is not a valid meter type", level: .warning)
            }
        }
        return cls.init(name: section.name, section: section, skin: self, type: type)
    }

    // MARK: Update cycle

    /// One update: measures in order, then meters, then layout, OnRefreshAction (first time) / OnUpdateAction,
    /// then asks the host to redraw.
    public func update() {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed else { return }
        guard actionContext.updateDepth < Skin.maxUpdateDepth else {
            logOnce("!Update inside an update was ignored (would loop)", level: .warning)
            return
        }
        beginBurstIfNeeded()
        actionContext.updateDepth += 1
        defer {
            actionContext.updateDepth -= 1
            if actionContext.updateDepth == 0 && actionContext.depth == 0 { refreshOutsidePointerNeeds() }
        }
        environmentValid = false
        let envVisible = currentEnvironment().visible
        let currentVisState: VisibilityState = {
            if let prev = lastVisibilityState {
                if envVisible { return .visible }
                return prev == .hidden ? .hidden : .covered
            }
            if pendingInitialHidden { return .hidden }
            return envVisible ? .visible : .covered
        }()
        var fireInitialVisibility = false
        if lastVisibilityState == nil {
            lastVisibilityState = currentVisState
            fireInitialVisibility = true
        } else if lastVisibilityState != currentVisState {
            lastVisibilityState = currentVisState
            if !envVisible { hadInvisiblePhase = true }
            if !settings.onVisibilityChangeAction.isEmpty {
                execute(settings.onVisibilityChangeAction, from: rainmeterSection)
                if closed { return }
            }
        }
        if !envVisible { hadInvisiblePhase = true }
        let nowUptime = skinClock.uptime()
        let tickStep: Int
        if updateCount > 0, settings.invisibleUpdate != nil, settings.update > 0, hadInvisiblePhase,
           let lastUptime = lastTickUptime {
            let elapsedMs = max(0, (nowUptime - lastUptime) * 1000.0)
            tickStep = max(1, Int(floor((elapsedMs + 0.5) / Double(settings.update))))
        } else {
            tickStep = 1
        }
        if envVisible {
            lastTickUptime = nowUptime
            hadInvisiblePhase = false
        } else if let lastUptime = lastTickUptime, settings.update > 0 {
            lastTickUptime = lastUptime + Double(tickStep * settings.update) / 1000.0
        } else {
            lastTickUptime = nowUptime
        }

        // An action may unload the skin (`!Refresh`, `!DeactivateConfig` through the host): stop right there.
        var initialSampleMeasureNames: Set<String> = []
        for m in measures {
            let hits = m.consumeUpdateTicks(tickStep)
            let initialSample = hits == 0 && m.needsInitialSampleUpdate
            guard hits > 0 || initialSample else { continue }
            if initialSample { initialSampleMeasureNames.insert(m.name.lowercased()) }
            m.pendingUpdateHits = max(1, hits)
            m.readOptionsIfNeeded()
            m.performUpdate()
            m.pendingUpdateHits = 1
            if closed { return }
        }
        // Meters update and lay out in file order, so `[PreviousMeter:X]` and `r`/`R` see fresh values.
        resolveContainers()
        var needsSecondPass = false
        var placement = LayoutState()
        for m in meters {
            let hits = m.consumeUpdateTicks(tickStep)
            if hits > 0 || (!initialSampleMeasureNames.isEmpty
                                && meterReferencesAny(m, initialSampleMeasureNames)) {
                updateMeterNow(m)
            }
            if closed { return }
            if placement.place(m) { needsSecondPass = true }
        }
        meterFramesReady = true
        if needsSecondPass { layoutMeters() }
        layoutPending = false
        updateCount += 1
        updateSize()
        if updateCount == 1, !settings.onRefreshAction.isEmpty {
            execute(settings.onRefreshAction, from: rainmeterSection)
        }
        if !settings.onUpdateAction.isEmpty {
            execute(settings.onUpdateAction, from: rainmeterSection)
        }
        if fireInitialVisibility, !settings.onVisibilityChangeAction.isEmpty {
            if closed { return }
            execute(settings.onVisibilityChangeAction, from: rainmeterSection)
        }
        if pendingWakeAction {
            pendingWakeAction = false
            if !settings.onWakeAction.isEmpty { execute(settings.onWakeAction, from: rainmeterSection) }
        }
        if pendingDisplayMetricsAction {
            pendingDisplayMetricsAction = false
            if !settings.onDisplayMetricsChange.isEmpty {
                execute(settings.onDisplayMetricsChange, from: rainmeterSection)
            }
        }
        if closed { return }
        needsDisplay()
    }

    /// Re-reads (when needed) and updates one meter, then runs its OnUpdateAction.
    private func updateMeterNow(_ m: Meter) {
        actionContext.budget.used += 1
        m.readOptionsIfNeeded()
        m.updateMeter()
        m.noteDrawChange()
        if !m.onUpdateAction.isEmpty { execute(m.onUpdateAction, from: m) }
    }

    /// Meters updated by a bang (`!UpdateMeter`, `!UpdateMeterGroup`), in file order. The layout is marked stale after
    /// each one, not only at the end: a later meter of the same bang that reads an earlier one's geometry
    /// (`W=([A:W] + 1)`, `X=([B:W] + 10)`) sees it laid out anew, as in an update. Nothing is laid out unless such a
    /// read happens (`layoutIfPending`).
    private func updateMetersNow(_ list: [Meter]) {
        for m in list {
            updateMeterNow(m)
            layoutPending = true
        }
        layoutPending = true
    }

    /// A measure updated by a bang (`!UpdateMeasure`, `!UpdateMeasureGroup`): options re-read when needed.
    private func updateMeasureNow(_ m: Measure) {
        actionContext.budget.used += 1
        m.readOptionsIfNeeded()
        m.performUpdate()
    }

    private func meterReferencesAny(_ meter: Meter, _ measureKeys: Set<String>) -> Bool {
        if meter.dynamicVariables { return true }
        return meter.numberedOptions("MeasureName").contains { entry in
            measureKeys.contains(entry.value.trimmingCharacters(in: CharacterSet.whitespaces).lowercased())
        }
    }

    /// Evaluates a measure whose first asynchronous sample arrived before its `UpdateDivider` elapsed and refreshes
    /// meters referencing it without advancing unrelated `UpdateDivider` counters.
    func refreshMeasureFromFirstSample(_ m: Measure) {
        assertOwned()
        guard !closed, !m.disabled, !m.paused else { return }
        beginWork()
        defer { endWork() }
        m.readOptionsIfNeeded()
        m.performUpdate()
        if closed { return }
        let targetKeys: Set<String> = [m.name.lowercased()]
        var updatedAnyMeter = false
        for meter in meters where meterReferencesAny(meter, targetKeys) {
            meter.readOptionsIfNeeded()
            meter.updateMeter()
            meter.noteDrawChange()
            updatedAnyMeter = true
            if closed { return }
        }
        if updatedAnyMeter {
            layoutMeters()
            layoutPending = false
            updateSize()
            needsDisplay()
        }
    }

    /// Recomputes meter frames (relative positioning) and, when allowed, the skin size.
    public func layout() {
        assertOwned()
        beginWork()
        defer { endWork() }
        layoutPending = false
        resolveContainers()
        layoutMeters()
        updateSize()
    }

    /// Meter positions and sizes for readers that come before the first update has laid the meters out.
    ///
    /// Frames are computed by the first update's meter pass (and then by every layout). Earlier readers — a Lua
    /// script's main chunk (it runs while the skin loads), its `Initialize()` and first `Update()` (`Meter:GetX()`,
    /// `GetW()`…), and `[Meter:X]` / `[Meter:W]` section variables read by measures in the first update or by dynamic
    /// options while the skin loads — would otherwise read 0. The first such read lays the meters out provisionally
    /// from their options: X / Y with `r` / `R`, W / H, Padding, Hidden, Container, image and shape sizes, and for
    /// String meters the text of Text / Prefix / Postfix with the bound measures' current (at load: initial) values.
    /// Meters whose options were not read yet (the main chunk runs while the measures are read) are read now, with
    /// the load-time rules. The skin size is not computed (`updateSize` waits for the end of the first update), so a
    /// skin without DynamicWindowSize still gets its size from its first real update. The first update replaces
    /// every provisional frame. Rainmeter does not document when meter geometry becomes available; this is a
    /// judgment call (docs/compat/engine.md, "Meter geometry before the first update").
    func ensureMeterGeometry() {
        guard !meterFramesReady, !closed else { return }
        // Set first: a meter option read below that asks for geometry again (`[OtherMeter:X]` in a dynamic meter)
        // gets the frames as they are instead of recursing.
        meterFramesReady = true
        if !optionsLoaded {
            for m in meters where m.needsOptionRead { m.readOptionsIfNeeded() }
        }
        for m in meters { m.prepareProvisionalLayout() }
        resolveContainers()
        layoutMeters()
    }

    /// Set once meter frames have been computed (by a layout, the first update's meter pass, or
    /// `ensureMeterGeometry`); before that every frame is zero.
    private var meterFramesReady = false

    /// `!UpdateMeter` only marks the layout as stale; it is recomputed once when a meter section variable
    /// (`[Meter:W]`) is read, at the end of the outermost action, or by the next `!Redraw` / update — instead of
    /// after every one of `[!UpdateMeter A][!UpdateMeter B]…` (each layout measures every String meter's text).
    func layoutIfPending() {
        if layoutPending { layout() }
    }

    /// Relative positioning state while walking the meters in file order (see `Meter` for the Container rules).
    private struct LayoutState {
        var previous: Meter?
        var previousContent: [ObjectIdentifier: Meter] = [:]
        var placed: Set<ObjectIdentifier> = []

        /// Places `m`; returns true when it is content of a container that comes later in the file (so its
        /// position used the container's previous frame and needs a second pass).
        mutating func place(_ m: Meter) -> Bool {
            var stale = false
            if let c = m.container {
                let key = ObjectIdentifier(c)
                m.layout(after: previousContent[key], in: c)
                previousContent[key] = m
                stale = !placed.contains(key)
            } else {
                m.layout(after: previous)
                previous = m
            }
            placed.insert(ObjectIdentifier(m))
            return stale
        }
    }

    private func layoutMeters() {
        meterFramesReady = true
        var needsSecondPass = false
        var state = LayoutState()
        for m in meters where state.place(m) { needsSecondPass = true }
        if needsSecondPass {
            state = LayoutState()
            for m in meters { _ = state.place(m) }
        }
    }

    /// Validates `Container=` options (no self reference, no nesting) and marks the containers.
    private func resolveContainers() {
        var anyContainer = false
        for m in meters where !m.containerName.isEmpty {
            anyContainer = true
            break
        }
        guard anyContainer || meters.contains(where: { $0.container != nil || $0.isContainer }) else { return }
        // Set once each, not reset and set again: the skin's snapshot follows every change of them.
        var containers: Set<ObjectIdentifier> = []
        defer { for m in meters { m.isContainer = containers.contains(ObjectIdentifier(m)) } }
        for m in meters {
            guard !m.containerName.isEmpty else {
                m.container = nil
                continue
            }
            if let target = meter(named: m.containerName), target !== m, target.containerName.isEmpty {
                m.container = target
                containers.insert(ObjectIdentifier(target))
            } else {
                m.container = nil
                // An authoring error (Rainmeter rejects it too): a log line, not a compatibility issue.
                logOnce("Container=\(m.containerName) on [\(m.name)] is invalid (missing, itself, or nested)",
                        level: .warning)
            }
        }
    }

    /// Computes the window size from the meters (and the background). Without `DynamicWindowSize` it is computed
    /// once, at the end of the first update — not earlier: a `!Redraw` / `!UpdateMeter` that an IfCondition,
    /// IfAboveAction… runs while the measures of the first update are still updating (EasyInfo's blinking clock)
    /// would otherwise size the window from meters that have not been updated yet (every String meter still empty),
    /// and the skin would stay cut off.
    private func updateSize(force: Bool = false) {
        guard force || !sizeComputed || settings.dynamicWindowSize else { return }
        // Also for `!MoveMeter` ("the size of the skin window is re-evaluated"): during the first update the end of
        // that update computes it.
        guard updateCount > 0 else { return }
        sizeComputed = true
        let mode2Margins = settings.backgroundMode == 2 ? settings.backgroundMargins : .zero
        var w = settings.backgroundMode == 2 ? max(0, mode2Margins.left) : 0.0
        var h = settings.backgroundMode == 2 ? max(0, mode2Margins.top) : 0.0
        // Content meters are clipped to their container, so only the container counts.
        for meter in meters where !meter.hidden && meter.container == nil {
            w = max(w, meter.frame.maxX)
            h = max(h, meter.frame.maxY)
        }
        if settings.backgroundMode == 2 {
            w = max(0, w + mode2Margins.right)
            h = max(0, h + mode2Margins.bottom)
        }
        // BackgroundMode=0 draws the image at its own size — after ImageCrop / ImageRotate (and EXIF orientation when
        // asked for) — so the window is at least that big.
        if let size = backgroundImageSize() {
            w = max(w, size.width)
            h = max(h, size.height)
        }
        width = Skin.side(settings.skinWidth ?? w)
        height = Skin.side(settings.skinHeight ?? h)
    }

    /// The size a `BackgroundMode=0` image is drawn at (nil without one, or when the image cannot be read).
    private func backgroundImageSize() -> (width: Double, height: Double)? {
        guard let bg = settings.backgroundImage, settings.backgroundMode == 0,
              let raw = host?.imageSize(atPath: bg) else { return nil }
        let options = settings.backgroundImageOptions
        let orientation = options.useExifOrientation
            ? ((host as? SkinImageQueries)?.imageExifOrientation(atPath: bg) ?? 1) : 1
        return options.displaySize(imageWidth: raw.width, imageHeight: raw.height, exifOrientation: orientation)
    }

    /// What the window is sized from, as it is laid out now (the editor's overflow handling, docs/editor-friendly.md
    /// §9.10): the union of the visible meters that are not content of a container (with their current frames, so a
    /// live preview counts) and a `BackgroundMode=0` image at the origin. Unlike the window it is not clipped at the
    /// origin: a meter at a negative X or Y gives a negative `x` / `y` (the part the desktop cuts off). Empty content
    /// is the zero rectangle at the origin.
    public func contentBounds() -> SkinRect {
        var minX = Double.infinity, minY = Double.infinity, maxX = -Double.infinity, maxY = -Double.infinity
        func add(_ x: Double, _ y: Double, _ right: Double, _ bottom: Double) {
            guard x.isFinite, y.isFinite, right.isFinite, bottom.isFinite else { return }
            minX = min(minX, x)
            minY = min(minY, y)
            maxX = max(maxX, right)
            maxY = max(maxY, bottom)
        }
        for meter in meters where !meter.hidden && meter.container == nil {
            add(meter.frame.x, meter.frame.y, meter.frame.maxX, meter.frame.maxY)
        }
        if let size = backgroundImageSize() { add(0, 0, size.width, size.height) }
        guard minX <= maxX, minY <= maxY else { return SkinRect() }
        return SkinRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// The window size the engine gives content with these bounds: from the origin to their right and bottom edges
    /// (whatever lies left of or above the origin is cut off), unless `SkinWidth` / `SkinHeight` fix it.
    public func size(for bounds: SkinRect) -> SkinSize {
        SkinSize(width: Skin.side(settings.skinWidth ?? max(bounds.maxX, 0)),
                 height: Skin.side(settings.skinHeight ?? max(bounds.maxY, 0)))
    }

    /// Largest skin width / height in points. Judgment (the manual gives no limit): larger than any screen, small
    /// enough that no window or backing store the host makes from it can explode.
    public static let maxSide = 16_384.0

    /// A skin side: non-finite → 1, otherwise within 1…`maxSide`.
    static func side(_ v: Double) -> Double {
        v.isFinite ? v.clamped(1, maxSide) : 1
    }

    public func redraw() {
        assertOwned()
        beginWork()
        defer { endWork() }
        layout()
        needsDisplay()
    }

    /// Asks the host to draw the skin as it is laid out now, after telling it where the glass goes when that changed.
    private func needsDisplay() {
        refreshGlassRegions()
        host?.skinNeedsDisplay(self)
    }

    /// Recomputes `glassRegions` and tells the host when they changed (a skin without glass costs a look at each
    /// meter).
    private func refreshGlassRegions() {
        let regions = currentGlassRegions()
        guard regions != glassRegions else { return }
        glassRegions = regions
        host?.skinGlassRegionsChanged(self, regions: regions)
    }

    /// The host calls this when the fonts available to the skin changed after it was laid out — a font registered
    /// later (another skin's `@Resources/Fonts`, a font file added and picked up by a refresh): every String meter is
    /// measured again and the window size is computed again once, even without `DynamicWindowSize` (the size from
    /// the first update was measured with a fallback font). Mac-only: Rainmeter loads a skin's fonts before it
    /// measures anything. Nothing happens before the first update (that update measures everything anyway).
    public func fontsDidChange() {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed, updateCount > 0 else { return }
        layout()
        updateSize(force: true)
        needsDisplay()
    }

    /// Runs OnCloseAction; call before the skin is unloaded. Afterwards the skin no longer updates and pending
    /// `!Delay` actions are dropped.
    public func close() {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed else { return }
        if !settings.onCloseAction.isEmpty { execute(settings.onCloseAction, from: rainmeterSection) }
        // Stop plugin timers, pings, samplers, child processes and web requests now, not when the measures are
        // released — and the meters' own timers (Bitmap transitions).
        for m in measures { (m as? PluginLifecycle)?.skinWillClose() }
        for m in meters { (m as? PluginLifecycle)?.skinWillClose() }
        closed = true
        generation += 1
        pendingHostSuspensions = 0
        pendingLocalBackgroundWork = 0
        // Cancelled rather than left to find the skin closed: they let go of what they hold at once.
        for work in pendingDelays.values { work.cancel() }
        pendingDelays = [:]
        refreshOutsidePointerNeeds()
    }

    /// The host calls this when the skin window gains (`true`) or loses focus: runs OnFocusAction /
    /// OnUnfocusAction. Judgment: the manual says these run "at the very end of the update cycle"; since focus
    /// changes happen between updates (and `Update=-1` skins never update again), they run right away.
    public func focusChanged(_ focused: Bool) {
        assertOwned()
        beginWork()
        defer { endWork() }
        if !focused {
            var dismissed = false
            for case let m as TextEditMeter in meters where m.isFocused {
                m.dismiss()
                dismissed = true
            }
            if dismissed, !closed { layout(); updateSize(force: true); needsDisplay() }
        }
        let action = focused ? settings.onFocusAction : settings.onUnfocusAction
        if !action.isEmpty { execute(action, from: rainmeterSection) }
    }

    /// The host calls this when the system wakes from sleep: `settings.onWakeAction` (read like every action option:
    /// `#Variables#` when the skin loads, section variables when it runs) runs "at the very end of the first update
    /// cycle" after that — right away for `Update=-1` skins, which do not update again. Call it before the catch-up
    /// update, so that update runs it. Nothing happens once the skin is closed.
    public func systemDidWake() {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed, !settings.onWakeAction.isEmpty else { return }
        if settings.update < 0 {
            execute(settings.onWakeAction, from: rainmeterSection)
        } else {
            pendingWakeAction = true
        }
    }

    /// The host calls this when display metrics (monitor resolution, work area, backing scale/DPI, or monitor list)
    /// change: `settings.onDisplayMetricsChange` runs at the end of the next update cycle, or immediately for skins
    /// whose effective update rate is stopped (`< 0`).
    public func displayMetricsDidChange() {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed else { return }
        environmentValid = false
        guard !settings.onDisplayMetricsChange.isEmpty else { return }
        if effectiveUpdate < 0 {
            execute(settings.onDisplayMetricsChange, from: rainmeterSection)
        } else {
            pendingDisplayMetricsAction = true
        }
    }

    /// Runs `OnVisibilityChangeAction` when skin visibility transitions among `.visible`, `.covered`, and `.hidden`,
    /// and marks invisible tick tracking when hidden/occluded.
    public func visibilityDidChange(visible: Bool, hidden: Bool = false) {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed else { return }
        environmentValid = false
        if !visible || hidden { hadInvisiblePhase = true }
        let newState: VisibilityState = hidden ? .hidden : (visible ? .visible : .covered)
        if lastVisibilityState == nil {
            pendingInitialHidden = hidden
            return
        }
        guard lastVisibilityState != newState else { return }
        lastVisibilityState = newState
        if !settings.onVisibilityChangeAction.isEmpty {
            execute(settings.onVisibilityChangeAction, from: rainmeterSection)
        }
    }

    /// Synchronizes the host's saved override after its window model accepts settings. Nil follows the host.
    public func applyHostZoomFactor(_ factor: Double?, previousEffectiveZoomFactor: Double? = nil) {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed, factor?.isFinite != false else { return }
        let previous = previousEffectiveZoomFactor ?? effectiveZoomFactor
        zoomFactorOverride = factor.map { ($0.clamped(0.1, 5) * 100).rounded() / 100 }
        followsDefaultZoom = false
        environmentValid = false
        if effectiveZoomFactor != previous { noteSnapshotChange(); needsDisplay() }
    }

    /// Applies a factor or Default before handing the setting to the host for persistence.
    private func applyZoomCommand(_ value: String) -> String? {
        let previous = effectiveZoomFactor
        let argument: String
        if value.caseInsensitiveCompare("Default") == .orderedSame {
            zoomFactorOverride = nil
            followsDefaultZoom = true
            argument = "Default"
        } else {
            guard !currentEnvironment().forceDefaultZoom,
                  let factor = OptionValue.number(value), factor.isFinite else { return nil }
            let rounded = (factor.clamped(0.1, 5) * 100).rounded() / 100
            zoomFactorOverride = rounded
            followsDefaultZoom = false
            argument = NumberFormatting.plain(rounded, maxDecimals: 2)
        }
        environmentValid = false
        if effectiveZoomFactor != previous { noteSnapshotChange(); needsDisplay() }
        return argument
    }

    public enum FileDragPhase: Equatable, Sendable {
        case entered
        case moved
        case exited
        case dropped
    }

    /// Forwards file drag-and-drop events from the skin window to `DragDropMeasure` instances.
    @discardableResult
    public func fileDragEvent(_ phase: FileDragPhase, files: [String], x: Double, y: Double) -> Bool {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed else { return false }
        var handled = false
        for case let measure as DragDropMeasure in measures {
            switch phase {
            case .entered:
                measure.handleDragEnter(files: files, x: x, y: y)
                if measure.contains(x: x, y: y) { handled = true }
            case .moved:
                measure.handleDragMove(files: files, x: x, y: y)
                if measure.contains(x: x, y: y) { handled = true }
            case .exited:
                measure.handleDragLeave(files: files, x: x, y: y)
                handled = true
            case .dropped:
                if measure.handleDrop(files: files, x: x, y: y) { handled = true }
            }
        }
        return handled
    }

    /// Forwards keyboard input from the skin window to the focused `TextEditMeter` (if any).
    @discardableResult
    public func keyEvent(_ key: TextEditMeter.KeyInput) -> Bool {
        assertOwned()
        beginWork()
        defer { endWork() }
        defer { mirror(.textEditKey(key)) }
        guard !closed else { return false }
        for case let meter as TextEditMeter in meters where meter.isFocused {
            if meter.handleKeyInput(key) {
                layout()
                updateSize(force: true)
                needsDisplay()
                return true
            }
        }
        return false
    }

    /// Clipboard operations run on the skin's owner; the host alone reads and writes the platform clipboard.
    public func textEditClipboard(cut: Bool) -> String? {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed, let meter = meters.compactMap({ $0 as? TextEditMeter }).first(where: \.isFocused) else { return nil }
        if !cut { return meter.clipboardText }
        let value = meter.cutSelection()
        layout()
        updateSize(force: true)
        needsDisplay()
        mirror(.textEditCut)
        return value
    }

    @discardableResult
    public func textEditPaste(_ value: String) -> Bool {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed, let meter = meters.compactMap({ $0 as? TextEditMeter }).first(where: \.isFocused) else { return false }
        let handled = meter.paste(value)
        if handled {
            layout()
            updateSize(force: true)
            needsDisplay()
            mirror(.textEditPaste(value))
        }
        return handled
    }

    public enum TextEditSelectionPhase: Equatable, Sendable { case dragged, ended }

    /// The pressed text meter keeps selection capture even after the pointer leaves its frame.
    @discardableResult
    public func textEditSelection(_ phase: TextEditSelectionPhase, x: Double, y: Double) -> Bool {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed, let meter = pressedMeter as? TextEditMeter, meter.isFocused else { return false }
        if phase == .dragged { meter.extendSelection(to: SkinPoint(x: x, y: y)) }
        else { meter.endSelection() }
        layout()
        updateSize(force: true)
        needsDisplay()
        mirror(.textEditSelection(phase, x: x, y: y))
        return true
    }

    public var hasFocusedTextEdit: Bool {
        assertOwned()
        return !closed && meters.contains { ($0 as? TextEditMeter)?.isFocused == true && !$0.hidden }
    }

    /// A caret is independent of Update, including skins whose update clock is disabled.
    public func blinkTextEditCaret() {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed else { return }
        var changed = false
        for case let meter as TextEditMeter in meters where !meter.hidden && meter.isFocused {
            if meter.toggleCaretBlink() { changed = true }
        }
        if changed { needsDisplay() }
    }

    /// What `MacOnAppearanceChangeAction` does when a skin does not set it: the skin loads again with the new values.
    public static let defaultAppearanceChangeAction = "[!Refresh]"

    /// The host calls this when the Mac switches between light and dark, the accent color changes, or the 12/24-hour
    /// clock, the first day of the week or the temperature unit does (Deskset extension; `SkinAppearance`): a skin that
    /// follows the appearance (`usesMacAppearance`) runs `MacOnAppearanceChangeAction`
    /// (`[!Refresh]` unless the skin says otherwise) with the new values — its `#MAC…#` variables resolved now, and
    /// `[Variables]` built from them (`Fg=#MACLABELCOLOR#`) updated first; other skins are left alone. Nothing happens
    /// once the skin is closed.
    public func appearanceDidChange() {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed, usesMacAppearance else { return }
        environmentValid = false
        refreshAppearanceVariables()
        let written = settings.macOnAppearanceChangeAction
        guard !written.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        execute(resolveStandardVariables(written, in: rainmeterSection), from: rainmeterSection)
    }

    /// Resolves the `[Variables]` definitions again with the current appearance (the other built-ins keep their
    /// load-time values, as `[Variables]` always has them): a definition built from an appearance variable takes the
    /// new value, unless a bang (`!SetVariable`) changed that variable since. Only skins whose `[Variables]` mention
    /// an appearance variable resolve anything.
    private func refreshAppearanceVariables() {
        guard let entries = document.section(named: "Variables")?.entries,
              entries.contains(where: { SkinAppearance.mentioned(in: $0.value) }) else { return }
        let appearance = currentEnvironment().appearance.variables
        let fresh = VariableResolver.resolveDefinitions(entries,
                                                        builtins: definitionBuiltins.merging(appearance) { _, new in new })
        for (key, value) in fresh where definedVariables[key] != value {
            if variables[key] == definedVariables[key] { variables[key] = value }
            definedVariables[key] = value
        }
    }

    /// Whether dragging may start at the point (skin coordinates): outside the `DragMargins` (a negative margin is
    /// measured from the opposite side, e.g. `DragMargins=0,-100,0,0` leaves only the bottom 100 points draggable).
    public func isInDragArea(x: Double, y: Double) -> Bool {
        Skin.isInDragArea(x: x, y: y, margins: settings.dragMargins, width: width, height: height)
    }

    /// `isInDragArea` for a skin of that size and those `DragMargins`.
    static func isInDragArea(x: Double, y: Double, margins m: SkinInsets, width: Double, height: Double) -> Bool {
        func edge(_ v: Double, _ size: Double) -> Double { v >= 0 ? v : size + v }
        let left = edge(m.left, width), top = edge(m.top, height)
        let right = width - edge(m.right, width), bottom = height - edge(m.bottom, height)
        return x >= left && x < right && y >= top && y < bottom
    }

    /// True when the skin belongs to a skin group (`Group=` in `[Rainmeter]`), for the skin group bangs and
    /// `!SetVariableGroup`, which the host dispatches. Supports `Group=a|b` (OR) and `Group=a&b` (AND).
    public func isInSkinGroup(_ group: String) -> Bool {
        let raw = group.trimmingCharacters(in: .whitespaces)
        let selector = Skin.groupTarget(in: raw) ?? raw
        return SkinSection.matchesGroupSelector(selector, in: settings.groups)
    }

    // MARK: Lookup

    public func measure(named name: String) -> Measure? { measureIndex[name.trimmingCharacters(in: .whitespaces).lowercased()] }
    public func meter(named name: String) -> Meter? { meterIndex[name.trimmingCharacters(in: .whitespaces).lowercased()] }
    public func section(named name: String) -> SkinSection? {
        let key = name.trimmingCharacters(in: .whitespaces).lowercased()
        if key == "rainmeter" { return rainmeterSection }
        return measureIndex[key] ?? meterIndex[key]
    }

    /// A section usable as a MeterStyle: any section except `[Rainmeter]`, `[Variables]` and `[Metadata]`.
    func styleSection(named name: String) -> IniSection? {
        let key = name.lowercased()
        if key == "rainmeter" || key == "variables" || key == "metadata" { return nil }
        return sectionIndex[key]
    }

    /// The options of a MeterStyle section keyed by lowercased name (see `styleSection(named:)`), built once.
    func styleValues(named name: String) -> [String: String]? {
        let key = name.lowercased()
        if let cached = styleValueIndex[key] { return cached }
        guard let section = styleSection(named: key) else { return nil }
        let values = SkinSection.index(section)
        styleValueIndex[key] = values
        return values
    }

    /// Measure or `$Skin…` / `$Display…` number for formulas (Calc `Formula`, `IfCondition`, formulas in options and
    /// bangs): measure names and `$Skin…` / `$Display…` / `$DisplayDevice…` are identifiers. A disabled measure is 0.
    func formulaValue(of identifier: String, from section: SkinSection?) -> Double? {
        if identifier.hasPrefix("$") {
            guard let entry = skinOrDisplayNumericEntry(identifier) else { return nil }
            if !optionsLoaded, let section, section.tracksSectionVariables {
                section.mentionsSectionVariables = true
            }
            return entry.value
        }
        guard let m = measureIndex[identifier.lowercased()] else { return nil }
        if !optionsLoaded, let section, section.tracksSectionVariables {
            section.mentionsSectionVariables = true
        }
        return m.value
    }

    // MARK: Variables

    public func variable(_ name: String) -> String? {
        variableValue(name, section: nil)
    }

    /// The skin's variables as it runs them, sorted by name: for summaries of its state (the runtime design: two runs
    /// that took the same inputs list the same variables) and for seeding another instance of the widget with the ones
    /// set while it ran (`runtimeState(as:including:)`, which compares them with `variableDefinitions`). Its
    /// `[Variables]` as loaded — after `!WriteKeyValue` and a refresh, the values written — with what `!SetVariable`
    /// changed since, and the built-in variables fixed at load (`#@#`, `#CURRENTCONFIG#`, `#SKINSPATH#`…). The built-ins
    /// that follow the window, the screens and the appearance (`#CURRENTCONFIGX#`, `#SCREENAREAWIDTH#`, `#MACDARKMODE#`…)
    /// are read when used and not listed. An editor preview's values are not the skin's: what a preview replaced is
    /// listed (or nothing, for a variable only the preview made). Names are lower case: variable names are not
    /// case-sensitive.
    public var runtimeVariables: [SkinVariable] {
        assertOwned()
        var values = variables
        for (key, saved) in previewSavedVariables {
            if let saved { values[key] = saved } else { values.removeValue(forKey: key) }
        }
        return values.map { SkinVariable(name: $0.key, value: $0.value) }.sorted { $0.name < $1.name }
    }

    /// `!SetVariable`: built-in variables "cannot be directly modified by actions in a skin".
    public func setVariable(_ name: String, _ value: String) {
        assertOwned()
        let key = name.trimmingCharacters(in: .whitespaces).lowercased()
        guard !key.isEmpty else { return }
        if BuiltInVariables.isBuiltIn(key) || key == "currentsection" {
            log("!SetVariable: built-in variable #\(name)# cannot be changed", level: .warning)
            return
        }
        variables[key] = value
    }

    /// Resolves variables in `text`; section variables too when `sectionVariables` is true.
    public func resolve(_ text: String, in section: SkinSection?, sectionVariables: Bool) -> String {
        if !Skin.containsVariableSyntax(text, dollar: actionContext.mouse != nil, percent: expandsLegacyEnvironment) {
            return text
        }
        return resolver(for: section, sectionVariables: sectionVariables).resolve(text)
    }

    /// Replaces only `#Var#` (used when action options are read).
    public func resolveStandardVariables(_ text: String, in section: SkinSection?) -> String {
        if !text.utf8.contains(UInt8(ascii: "#")) { return text }
        return resolver(for: section, sectionVariables: false).resolveStandardVariables(text)
    }

    /// Rainmeter 5.0: `%Name%` environment variables are expanded unless the skin opts into `SyntaxVersion=2`
    /// (`[%Name]` works in both).
    var expandsLegacyEnvironment: Bool { settings.syntaxVersion < 2 }

    /// Quick reject for `resolve`: `#`, `[` (or `$` while a mouse action runs, `%` for SyntaxVersion=1). A byte scan:
    /// `String.contains("#")` resolves to Foundation's substring search, which was a large part of every dynamic
    /// option read.
    private static func containsVariableSyntax(_ text: String, dollar: Bool, percent: Bool = false) -> Bool {
        let hash = UInt8(ascii: "#"), open = UInt8(ascii: "["), sign = UInt8(ascii: "$"), pct = UInt8(ascii: "%")
        return text.utf8.contains { $0 == hash || $0 == open || (dollar && $0 == sign) || (percent && $0 == pct) }
    }

    private func resolver(for section: SkinSection?, sectionVariables: Bool) -> VariableResolver {
        var resolver = VariableResolver(
            variableLookup: { [unowned self] name in self.variableValue(name, section: section) },
            sectionLookup: sectionVariables ? { [unowned self] name, parameter in
                self.sectionVariableValue(name, parameter)
            } : nil,
            eventLookup: actionContext.mouse.map { context in { name in Skin.mouseVariable(name, context) } },
            dollarLookup: { [unowned self] name in self.skinOrDisplayVariable(name) })
        resolver.legacyEnvironmentVariables = expandsLegacyEnvironment
        return resolver
    }

    /// Resolves `[$Skin…]`, `[$Display…]`, `[$DisplayDevice…]` (with optional `:numberFormat` parameter),
    /// and `[$Input]` / `[$Input:MatchN]` while a `TextEditMeter` action is running.
    private func skinOrDisplayVariable(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if let ctx = actionContext.textEdit {
            let key = (trimmed.hasPrefix("$") ? String(trimmed.dropFirst()) : trimmed).lowercased()
            if key == "input" {
                return ctx.input
            }
            if key.hasPrefix("input:match"),
               let idx = Int(key.dropFirst("input:match".count).trimmingCharacters(in: .whitespaces)),
               idx >= 0 {
                return idx < ctx.matches.count ? ctx.matches[idx] : ""
            }
        }
        let namePart: String
        let paramPart: String?
        if let colon = trimmed.firstIndex(of: ":") {
            namePart = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces)
            paramPart = String(trimmed[trimmed.index(after: colon)...])
        } else {
            namePart = trimmed
            paramPart = nil
        }
        if paramPart == nil, let str = skinOrDisplayStringValue(namePart) {
            return str
        }
        guard let entry = skinOrDisplayNumericEntry(namePart) else { return nil }
        if let paramPart {
            guard case .number(let format) = SectionVariableParameter.parse(paramPart) else { return nil }
            return format.format(value: entry.value, minValue: 0, maxValue: 0)
        }
        if entry.isFloat {
            return NumberFormatting.plain(entry.value, maxDecimals: 10)
        }
        return formatInt(entry.value.rounded())
    }

    private func skinOrDisplayStringValue(_ rawName: String) -> String? {
        let key = rawName.trimmingCharacters(in: .whitespaces).lowercased()
        let body = key.hasPrefix("$") ? key.dropFirst() : Substring(key)
        guard let parsed = Skin.parseDisplayTarget(body), parsed.prop == "name" else {
            return nil
        }
        let env = currentEnvironment()
        let idx = parsed.explicitIndex
            ?? ((env.activeScreen >= 0 && env.activeScreen < env.screens.count) ? env.activeScreen : 0)
        guard idx >= 0, idx < env.screens.count else { return "" }
        if parsed.isDevice { return "\\\\.\\DISPLAY\(idx + 1)" }
        let name = env.screens[idx].name
        return name.isEmpty ? "Display \(idx + 1)" : name
    }

    private func skinOrDisplayNumericEntry(_ rawName: String) -> (value: Double, isFloat: Bool)? {
        let key = rawName.trimmingCharacters(in: .whitespaces).lowercased()
        let body = key.hasPrefix("$") ? key.dropFirst() : Substring(key)
        let env = currentEnvironment()
        if body.hasPrefix("skin") {
            let prop = body.dropFirst("skin".count)
            let screenIndex = (env.activeScreen >= 0 && env.activeScreen < env.screens.count) ? env.activeScreen : 0
            let dpi = max(screenIndex < env.screens.count ? env.screens[screenIndex].dpiFactor : 1.0, 0.25)
            let zoom = effectiveZoomFactor
            let skinW = width > 0 ? width : env.windowFrame.width
            let skinH = height > 0 ? height : env.windowFrame.height
            switch prop {
            case "x": return (env.windowFrame.x, false)
            case "y": return (env.windowFrame.y, false)
            case "w", "width": return (skinW, false)
            case "h", "height": return (skinH, false)
            case "physicalx": return ((env.windowFrame.x * dpi).rounded(), false)
            case "physicaly": return ((env.windowFrame.y * dpi).rounded(), false)
            case "physicalw", "physicalwidth": return ((skinW * dpi * zoom).rounded(), false)
            case "physicalh", "physicalheight": return ((skinH * dpi * zoom).rounded(), false)
            case "zoomedw", "zoomedwidth": return ((skinW * zoom).rounded(), false)
            case "zoomedh", "zoomedheight": return ((skinH * zoom).rounded(), false)
            case "dpifactor": return (dpi, true)
            case "zoomfactor": return (zoom, true)
            case "zpos": return (Double(env.zPosition), false)
            case "visible": return (env.visible ? 1.0 : 0.0, false)
            default: return nil
            }
        }
        guard body.hasPrefix("display") else { return nil }
        if body == "displaycount" || body == "displaydevicecount" {
            return (Double(env.screens.count), false)
        }
        if body.hasPrefix("displayvirtual") {
            let suffix = body.hasPrefix("displayvirtualscreen")
                ? body.dropFirst("displayvirtualscreen".count)
                : body.dropFirst("displayvirtual".count)
            var virtual = env.screens.first?.area ?? SkinRect()
            for s in env.screens.dropFirst() {
                let minX = min(virtual.x, s.area.x), minY = min(virtual.y, s.area.y)
                let maxX = max(virtual.maxX, s.area.maxX), maxY = max(virtual.maxY, s.area.maxY)
                virtual = SkinRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
            }
            let dpi = max(env.screens.first?.dpiFactor ?? 1.0, 0.25)
            switch suffix {
            case "x": return (virtual.x, false)
            case "y": return (virtual.y, false)
            case "w", "width": return (virtual.width, false)
            case "h", "height": return (virtual.height, false)
            case "physicalx": return ((virtual.x * dpi).rounded(), false)
            case "physicaly": return ((virtual.y * dpi).rounded(), false)
            case "physicalw", "physicalwidth": return ((virtual.width * dpi).rounded(), false)
            case "physicalh", "physicalheight": return ((virtual.height * dpi).rounded(), false)
            default: return nil
            }
        }
        guard let parsed = Skin.parseDisplayTarget(body) else { return nil }
        let idx = parsed.explicitIndex
            ?? ((env.activeScreen >= 0 && env.activeScreen < env.screens.count) ? env.activeScreen : 0)
        let inRange = idx >= 0 && idx < env.screens.count
        let screen = inRange ? env.screens[idx] : SkinScreen(area: SkinRect(), workArea: SkinRect())
        let dpi = inRange ? max(screen.dpiFactor, 0.25) : 0.0
        switch parsed.prop {
        case "x": return (screen.area.x, false)
        case "y": return (screen.area.y, false)
        case "w", "width": return (screen.area.width, false)
        case "h", "height": return (screen.area.height, false)
        case "physicalx": return ((screen.area.x * dpi).rounded(), false)
        case "physicaly": return ((screen.area.y * dpi).rounded(), false)
        case "physicalw", "physicalwidth": return ((screen.area.width * dpi).rounded(), false)
        case "physicalh", "physicalheight": return ((screen.area.height * dpi).rounded(), false)
        case "workareax", "workx": return (screen.workArea.x, false)
        case "workareay", "worky": return (screen.workArea.y, false)
        case "workareaw", "workareawidth", "workw", "workwidth": return (screen.workArea.width, false)
        case "workareah", "workareaheight", "workh", "workheight": return (screen.workArea.height, false)
        case "workareaphysicalx", "workphysicalx": return ((screen.workArea.x * dpi).rounded(), false)
        case "workareaphysicaly", "workphysicaly": return ((screen.workArea.y * dpi).rounded(), false)
        case "workareaphysicalw", "workareaphysicalwidth", "workphysicalw", "workphysicalwidth":
            return ((screen.workArea.width * dpi).rounded(), false)
        case "workareaphysicalh", "workareaphysicalheight", "workphysicalh", "workphysicalheight":
            return ((screen.workArea.height * dpi).rounded(), false)
        case "dpifactor": return (dpi, true)
        case "number": return (inRange ? Double(idx + 1) : 0.0, false)
        default: return nil
        }
    }

    private static func parseDisplayTarget(_ body: Substring) -> (isDevice: Bool, explicitIndex: Int?, prop: Substring)? {
        let isDevice: Bool
        var rest: Substring
        if body.hasPrefix("displaydevice") {
            isDevice = true
            rest = body.dropFirst("displaydevice".count)
        } else if body.hasPrefix("display") {
            isDevice = false
            rest = body.dropFirst("display".count)
        } else {
            return nil
        }
        let digits = rest.prefix(while: { $0.isASCII && $0.isNumber })
        let explicitIndex: Int?
        if !digits.isEmpty {
            guard let n = Int(digits), (1...32).contains(n) else { return nil }
            explicitIndex = n - 1
            rest = rest.dropFirst(digits.count)
        } else {
            explicitIndex = nil
        }
        guard !rest.isEmpty else { return nil }
        return (isDevice, explicitIndex, rest)
    }

    /// Mouse position while a mouse action runs, for `$MouseX$`, `$MouseY$`, `$MouseX:%$`, `$MouseY:%$`
    /// (relative to the meter that defines the action, or to the skin for `[Rainmeter]` actions).
    private struct MouseContext {
        var x: Double
        var y: Double
        var width: Double
        var height: Double
        /// False for the actions of `Plugin=Mouse` measures, which replace only `$MouseX$` and `$MouseY$`.
        var percentForms = true
    }

    /// `[$Input]` and `[$Input:MatchN]` while a `TextEditMeter` action (`OnFocusAction`, `OnSubmitAction`,
    /// `OnDismissAction`) runs.
    private struct TextEditInputContext {
        var input: String
        var matches: [String]
    }

    func executeWithTextEditInput(from meter: TextEditMeter, action: String) {
        let input = meter.actionInputValue
        let matches = meter.actionInputMatches(for: input)
        let saved = actionContext.textEdit
        actionContext.textEdit = TextEditInputContext(input: input, matches: matches)
        defer { actionContext.textEdit = saved }
        execute(action, from: meter)
    }

    private static func mouseVariable(_ name: String, _ c: MouseContext) -> String? {
        func percent(_ v: Double, _ size: Double) -> String? {
            guard c.percentForms else { return nil }
            return size > 0 ? String(Int((v / size * 100).rounded(.down).clamped(0, 100))) : "0"
        }
        switch name.trimmingCharacters(in: .whitespaces).lowercased() {
        case "mousex": return String(Int(c.x.rounded(.down).clamped(-1e9, 1e9)))
        case "mousey": return String(Int(c.y.rounded(.down).clamped(-1e9, 1e9)))
        case "mousex:%": return percent(c.x, c.width)
        case "mousey:%": return percent(c.y, c.height)
        default: return nil
        }
    }

    private func withMouse(x: Double, y: Double, in frame: SkinRect, _ body: () -> Void) {
        let saved = actionContext.mouse
        actionContext.mouse = MouseContext(x: x - frame.x, y: y - frame.y, width: frame.width, height: frame.height)
        body()
        actionContext.mouse = saved
    }

    /// Runs an action of a measure that follows the mouse itself (`Plugin=Mouse`) for the pointer at skin point
    /// (x, y): `$MouseX$` / `$MouseY$` are that point, or with `relativeToSkin` false the same point relative to
    /// the current monitor (or primary screen's top-left corner for `Plugin=Slider`, as `!Move` and `#CURRENTCONFIGX#`
    /// use).
    func executePointerAction(_ action: String, from section: SkinSection, x: Double, y: Double,
                              relativeToSkin: Bool, screenPoint: (x: Double, y: Double)? = nil) {
        if actionContext.depth == 0 && actionContext.updateDepth == 0 { environmentValid = false }
        var px = x, py = y
        if !relativeToSkin {
            let env = currentEnvironment()
            if let screenPoint {
                px = screenPoint.x
                py = screenPoint.y
            } else {
                let frame = env.windowFrame
                px += frame.x
                py += frame.y
            }
            if !(section is SliderMeasure), !env.screens.isEmpty {
                let screen = env.screens.first { s in
                    px >= s.area.x && px < s.area.x + s.area.width
                        && py >= s.area.y && py < s.area.y + s.area.height
                } ?? env.screens[min(max(env.activeScreen, 0), env.screens.count - 1)]
                px -= screen.area.x
                py -= screen.area.y
            }
        }
        let saved = actionContext.mouse
        actionContext.mouse = MouseContext(x: px, y: py, width: 0, height: 0, percentForms: false)
        execute(action, from: section)
        actionContext.mouse = saved
    }

    /// Notifies the host of the active `!Mouse:StartCapture` measure on this skin (nil when none is active).
    func notifyMouseCaptureChanged() {
        let request: MouseCaptureRequest?
        if closed {
            request = nil
        } else if let m = measures.lazy.compactMap({ $0 as? MouseMeasure })
            .first(where: { $0.isCapturing && !$0.closed && !$0.disabled && !$0.paused }) {
            request = MouseCaptureRequest(measureName: m.name,
                                          overlayColor: m.captureOverlayColor,
                                          overlayCursorName: m.captureOverlayCursorName,
                                          relativeToSkin: m.settings.relativeToSkin)
        } else {
            request = nil
        }
        host?.skin(self, mouseCaptureRequest: request)
    }

    /// Completes an active `!Mouse:StartCapture` release from the host's screen-wide capture overlay.
    public func completeMouseCapture(measureName: String, button: MouseButton, skinX: Double, skinY: Double,
                                     screenPoint: (x: Double, y: Double)? = nil) {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed, let m = measure(named: measureName) as? MouseMeasure else { return }
        m.completeCapturedRelease(button: button, skinX: skinX, skinY: skinY, screenPoint: screenPoint)
    }

    /// Cancels an active `!Mouse:StartCapture` session on the named measure (or all `Mouse` measures when nil)
    /// without firing a mouse-up action.
    public func cancelMouseCapture(measureName: String? = nil) {
        assertOwned()
        beginWork()
        defer { endWork() }
        for m in measures.compactMap({ $0 as? MouseMeasure }) {
            if let measureName, m.name.caseInsensitiveCompare(measureName) != .orderedSame { continue }
            if m.isCapturing { m.stopCapture() }
        }
    }

    private func variableValue(_ name: String, section: SkinSection?) -> String? {
        let key = name.lowercased()
        if key == "currentsection" { return section?.name ?? "" }
        if let dynamic = dynamicBuiltIn(key) { return dynamic }
        return variables[key]
    }

    /// The built-in variables the manual calls dynamic: `CURRENTCONFIGX/Y/WIDTH/HEIGHT`, `CURRENTCONFIGZPOS`,
    /// `CONFIGEDITOR` and all monitor variables, and Deskset's Mac appearance variables (reading one marks the skin
    /// as using them). nil for every other name.
    private func dynamicBuiltIn(_ key: String) -> String? {
        if key.hasPrefix("mac"), BuiltInVariables.isMacAppearanceKey(key) {
            usesMacAppearance = true
            return currentEnvironment().appearance.variableValue(key)
        }
        let isConfigVariable = key.hasPrefix("currentconfig") && key.utf8.count > 13
        let isMonitorVariable = key.hasPrefix("workarea") || key.hasPrefix("screenarea") || key.hasPrefix("pworkarea")
            || key.hasPrefix("pscreenarea") || key.hasPrefix("vscreenarea")
        guard isConfigVariable || isMonitorVariable || key == "configeditor" else { return nil }
        let env = currentEnvironment()
        switch key {
        case "currentconfigx": return formatInt(env.windowFrame.x)
        case "currentconfigy": return formatInt(env.windowFrame.y)
        case "currentconfigwidth": return formatInt(env.windowFrame.width)
        case "currentconfigheight": return formatInt(env.windowFrame.height)
        case "currentconfigzpos": return String(env.zPosition)
        case "currentconfigzoom": return String(Int((effectiveZoomFactor * 100).rounded()))
        case "configeditor": return env.configEditor
        default: return monitorVariable(key, env)
        }
    }

    /// `#WORKAREAX#` (current monitor), `#PWORKAREAX#` (primary), `#VSCREENAREAX#` (virtual screen) and
    /// `#WORKAREAX@N#` (monitor N, 1-based) and the Y / WIDTH / HEIGHT and SCREENAREA forms.
    private func monitorVariable(_ key: String, _ env: SkinEnvironment) -> String? {
        var base = key
        var screen: Int?
        if key.utf8.contains(UInt8(ascii: "@")) {
            guard let parsed = BuiltInVariables.monitorVariable(key), parsed.monitor >= 1 else { return nil }
            base = parsed.base.lowercased()
            screen = parsed.monitor - 1
        }
        let rect: SkinRect
        let rest: Substring
        func pick(_ index: Int, work: Bool) -> SkinRect? {
            guard index >= 0, index < env.screens.count else { return nil }
            return work ? env.screens[index].workArea : env.screens[index].area
        }
        if base.hasPrefix("vscreenarea") {
            guard var virtual = env.screens.first?.area else { return nil }
            for s in env.screens.dropFirst() {
                let minX = min(virtual.x, s.area.x), minY = min(virtual.y, s.area.y)
                let maxX = max(virtual.maxX, s.area.maxX), maxY = max(virtual.maxY, s.area.maxY)
                virtual = SkinRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
            }
            rect = virtual
            rest = base.dropFirst("vscreenarea".count)
        } else if base.hasPrefix("pscreenarea") || base.hasPrefix("pworkarea") {
            guard let r = pick(0, work: base.hasPrefix("pwork")) else { return nil }
            rect = r
            rest = base.dropFirst(base.hasPrefix("pwork") ? "pworkarea".count : "pscreenarea".count)
        } else if base.hasPrefix("screenarea") || base.hasPrefix("workarea") {
            let work = base.hasPrefix("work")
            let index = screen ?? env.currentScreen
            guard let r = pick(index, work: work) ?? (screen == nil ? pick(0, work: work) : nil) else { return nil }
            rect = r
            rest = base.dropFirst(work ? "workarea".count : "screenarea".count)
        } else {
            return nil
        }
        switch rest {
        case "x": return formatInt(rect.x)
        case "y": return formatInt(rect.y)
        case "width": return formatInt(rect.width)
        case "height": return formatInt(rect.height)
        default: return nil
        }
    }

    /// The host's facts changed between two pieces of work (the window moved, as the main thread reports it): the next
    /// read asks the host again, also outside an update or action (a reader with exclusive access, which is no piece of
    /// work). Within a piece of work the facts it read stay, as ever.
    public func hostFactsChanged() {
        assertOwned()
        if workDepth == 0 { environmentValid = false }
    }

    /// Marks cached host environment stale immediately (used when the skin's own bang alters window state).
    public func invalidateEnvironment() {
        assertOwned()
        environmentValid = false
    }

    /// Fresh window frame in screen coordinates (refreshes the cached host environment at top level).
    func freshWindowFrame() -> SkinRect {
        if actionContext.depth == 0 && actionContext.updateDepth == 0 { environmentValid = false }
        return currentEnvironment().windowFrame
    }

    /// Host facts, fetched at most once per update / top-level action.
    func currentEnvironment() -> SkinEnvironment {
        if !environmentValid {
            environmentCache = host?.environment(for: self) ?? SkinEnvironment(windowFrame: SkinRect(width: width,
                                                                                                      height: height))
            if environmentCache.windowFrame == SkinRect() {
                environmentCache.windowFrame = SkinRect(width: width, height: height)
            }
            environmentValid = true
        }
        return environmentCache
    }

    private func sectionVariableValue(_ name: String, _ parameter: SectionVariableParameter) -> String? {
        let key = name.lowercased()
        if let m = measureIndex[key] {
            switch parameter {
            case .none:
                return m.stringValue
            case .number(let format):
                return format.format(value: m.value, minValue: m.minValue, maxValue: m.maxValue)
            case .keyword:
                switch parameter.knownKeyword {
                case .maxValue: return NumberFormatting.plain(m.maxValue)
                case .minValue: return NumberFormatting.plain(m.minValue)
                case .escapeRegExp: return SectionVariables.escapeRegExp(m.stringValue)
                case .encodeUrl: return SectionVariables.encodeUrl(m.stringValue)
                case .timestamp: return (m as? TimeMeasure).map { NumberFormatting.plain($0.timestamp) }
                default:
                    // [&Script:Function(args)], plugin functions.
                    if case .keyword(let call) = parameter, let f = m as? SectionVariableFunctions {
                        return f.sectionVariableFunction(call)
                    }
                    return nil
                }
            }
        }
        // "Section variables for meters have no value without a parameter."
        if let meter = meterIndex[key], case .keyword(let word) = parameter {
            ensureMeterGeometry()
            layoutIfPending()
            let f = meter.frame
            let lowerWord = word.lowercased()
            switch lowerWord {
            case "x": return formatInt(f.x)
            case "y": return formatInt(f.y)
            case "w": return formatInt(f.width)
            case "h": return formatInt(f.height)
            case "xw": return formatInt(f.maxX)
            case "yh": return formatInt(f.maxY)
            default:
                if let svg = meter as? SVGMeter,
                   lowerWord.hasPrefix("attribute("), word.hasSuffix(")") {
                    let inner = word.dropFirst("attribute(".count).dropLast()
                    let parts = inner.split(separator: ",", maxSplits: 1).map {
                        $0.trimmingCharacters(in: .whitespaces)
                    }
                    if parts.count == 2 {
                        return svg.attributeValue(selector: parts[0], attribute: parts[1])
                    }
                }
                return nil
            }
        }
        return nil
    }

    private func formatInt(_ v: Double) -> String {
        guard v.isFinite else { return "0" }
        return String(Int(v.rounded(.towardZero).clamped(-9e18, 9e18)))
    }

    func builtInVariables() -> [String: String] {
        let env = currentEnvironment()
        func dir(_ url: URL) -> String {
            let p = url.path
            return p.hasSuffix("/") ? p : p + "/"
        }
        var b: [String: String] = [
            "@": dir(resourcesDirectory),
            "currentpath": dir(directory),
            "currentfile": fileURL.lastPathComponent,
            "currentconfig": config,
            "rootconfig": rootConfig,
            "rootconfigpath": dir(rootConfigDirectory),
            "skinspath": dir(skinsDirectory),
            "settingspath": env.settingsPath,
            "programpath": env.programPath,
            "programdrive": "/",
            "addonspath": env.settingsPath + "Addons/",
            "pluginspath": env.settingsPath + "Plugins/",
            "crlf": BuiltInVariables.crlfValue,
            "configeditor": env.configEditor,
            "currentconfigzpos": String(env.zPosition),
            "currentconfigzoom": String(Int((effectiveZoomFactor * 100).rounded())),
        ]
        b.merge(env.appearance.variables) { _, mac in mac }
        // Monitor values as of load time (for [Variables] and @Include); options resolve them dynamically.
        for name in BuiltInVariables.names where name.hasSuffix("AREAX") || name.hasSuffix("AREAY")
            || name.hasSuffix("AREAWIDTH") || name.hasSuffix("AREAHEIGHT") {
            let key = name.lowercased()
            if let v = monitorVariable(key, env) { b[key] = v }
        }
        for i in env.screens.indices {
            for name in BuiltInVariables.monitorIndexedNames {
                let key = "\(name.lowercased())@\(i + 1)"
                if let v = monitorVariable(key, env) { b[key] = v }
            }
        }
        return b
    }

    // MARK: Paths

    /// Absolute path for a skin-relative path (relative to the skin folder); `\` becomes `/`.
    public func absolutePath(_ raw: String, relativeTo base: URL? = nil) -> String {
        var p = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\\", with: "/")
        if p.hasPrefix("\""), p.hasSuffix("\""), p.count >= 2 { p = String(p.dropFirst().dropLast()) }
        if p.hasPrefix("~") { p = (p as NSString).expandingTildeInPath }
        if p.hasPrefix("/") { return (p as NSString).standardizingPath }
        return ((base ?? directory).appendingPathComponent(p).path as NSString).standardizingPath
    }

    /// Image file path: `ImagePath` prefix + name, relative names resolved against the skin folder. Manual (Image
    /// meter, and every image option that refers to it): "If no file extension is included, .png is assumed" — `.png`
    /// is appended when the file name has no extension and no file of exactly that name exists (a name ending in
    /// `/` or `\` is left alone).
    ///
    /// A skin whose writes go to a recording's sandbox sees the copies of the files it wrote there (`readablePath`).
    public func imageFilePath(_ name: String, imagePath: String) -> String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if FileViewIcons.isMemoryPath(trimmedName) { return trimmedName }
        let trimmedPath = imagePath.trimmingCharacters(in: .whitespaces)
        let path: String
        if trimmedPath.isEmpty {
            path = absolutePath(name)
        } else {
            let base = URL(fileURLWithPath: absolutePath(trimmedPath), isDirectory: true)
            path = absolutePath(name, relativeTo: base)
        }
        let written = name.trimmingCharacters(in: .whitespaces)
        guard !written.isEmpty, !written.hasSuffix("/"), !written.hasSuffix("\\") else { return readablePath(path) }
        let last = (path as NSString).lastPathComponent
        guard !last.isEmpty, last != "/", (last as NSString).pathExtension.isEmpty else { return readablePath(path) }
        var isDirectory: ObjCBool = false
        let readable = readablePath(path)
        if FileManager.default.fileExists(atPath: readable, isDirectory: &isDirectory), !isDirectory.boolValue {
            return readable
        }
        return readablePath(path + ".png")
    }

    // MARK: Actions & bangs

    /// Executes an action string (`[!Bang …][…]`). Section variables in bang arguments are resolved at execution.
    /// Arguments written in `"""magic quotes"""` are passed literally.
    public func execute(_ actionText: String, from section: SkinSection?) {
        assertOwned()
        beginWork()
        defer { endWork() }
        if actionContext.depth == 0 && actionContext.updateDepth == 0 { environmentValid = false }
        let actions = ActionParser.parseDetailed(actionText)
        run(actions[...], from: section)
    }

    private func run(_ actions: ArraySlice<ParsedAction>, from section: SkinSection?) {
        guard actionContext.depth < Skin.maxActionDepth else {
            logOnce("Actions nested too deeply (an action keeps triggering itself); stopped", level: .error)
            return
        }
        withActionSequence {
            actionContext.depth += 1
            runRemaining(actions, from: section)
            actionContext.depth -= 1
            finishActionLayout()
        }
    }

    private func finishActionLayout() {
        if actionContext.depth == 0 && !closed { layoutIfPending() }
        if actionContext.depth == 0 && actionContext.updateDepth == 0 { refreshOutsidePointerNeeds() }
    }

    private func runRemaining(_ actions: ArraySlice<ParsedAction>, from section: SkinSection?) {
        var index = actions.startIndex
        // A bang that unloads the skin (e.g. !Refresh through the host) ends the rest of the action.
        while index < actions.endIndex && !closed {
            actionContext.budget.used += 1
            guard actionContext.budget.used <= Skin.maxBurstWork else {
                logOnce("Actions keep triggering each other (e.g. OnUpdateAction=[!UpdateMeter *] on several meters); "
                        + "the rest was skipped", level: .error)
                return
            }
            let parsed = actions[index]
            index += 1
            func resolved(_ value: String, _ position: Int) -> String {
                position < parsed.quoting.count && parsed.quoting[position] == .magic
                    ? value : resolve(value, in: section, sectionVariables: true)
            }
            // Even a filtered command reaches the wait below if its arguments ran inline Lua.
            switch parsed.action {
            case .bang(let bang):
                let literal = Set(parsed.quoting.indices.filter { parsed.quoting[$0] == .magic })
                let bang = Bang(name: bang.name, args: bang.args.enumerated().map { resolved($0.element, $0.offset) },
                                literalArguments: literal)
                if let actionPolicy, !actionPolicy.skin(self, allows: bang) { break }
                if bang.name == "delay" {
                    // "The lowest possible value is 16 milliseconds." Judgment: the rest of the action runs later
                    // on the skin's executor instead of blocking the skin; a refresh / unload (`close()`) cancels it.
                    let ms: Double = Formula.withLookup({ self.formulaValue(of: $0, from: section) }) {
                        let raw = literal.contains(0) ? nil : bang.args.first
                        return raw.flatMap { OptionValue.number($0) } ?? 0
                    }
                    let rest = Array(actions[index...])
                    let delay = min(max(ms, 16), 86_400_000) / 1000
                    let scheduled = generation
                    // Rainmeter blocks the skin during a delay, so it can never pile up delays; here e.g.
                    // `OnUpdateAction=[!Delay 60000]…` with Update=16 would queue thousands of pending actions.
                    guard pendingDelays.count < Skin.maxPendingDelays else {
                        logOnce("Too many pending !Delay actions; the rest of the action was skipped", level: .warning)
                        return
                    }
                    lastDelayID &+= 1
                    let id = lastDelayID
                    // `$MouseX$` and `[$Input]` in the delayed part still refer to the event that started the action.
                    let mouse = actionContext.mouse
                    let textEditInput = actionContext.textEdit
                    // Weak: a delay of up to a day must not keep a skin alive that is dropped without being closed.
                    pendingDelays[id] = executor.async(after: delay) { [weak self] in
                        guard let self else { return }
                        self.beginWork()
                        defer { self.endWork() }
                        self.pendingDelays[id] = nil
                        guard !self.closed, self.generation == scheduled else { return }
                        self.environmentValid = false
                        let saved = self.actionContext.mouse
                        let savedTextEdit = self.actionContext.textEdit
                        self.actionContext.mouse = mouse
                        self.actionContext.textEdit = textEditInput
                        self.run(rest[...], from: section)
                        self.actionContext.mouse = saved
                        self.actionContext.textEdit = savedTextEdit
                    }
                    return
                }
                perform(bang, from: section, literalArguments: literal)
            case .execute(let target, let arguments):
                let target = resolved(target, 0)
                let arguments = arguments.enumerated().map { resolved($0.element, $0.offset + 1) }
                if let actionPolicy, !actionPolicy.skin(self, allowsExecuting: target, arguments: arguments) { break }
                host?.skin(self, execute: target, arguments: arguments)
            }
            if isWaitingForHost {
                if index < actions.endIndex {
                    let rest = actions[index...]
                    afterHostBang { $0.runRemaining(rest, from: section) }
                }
                return
            }
        }
    }

    /// Bangs the engine performs itself. Their `Config` argument (found with `BangCatalog`) routes them to another
    /// skin through the host, or to every skin for `*`.
    private static let localBangs: Set<String> = [
        "setoption", "setoptiongroup", "setvariable", "writekeyvalue",
        "update", "redraw", "setupdate", "forceenablevisiblemode", "setzoomfactor", "setzoomfactorgroup",
        "updatemeter", "updatemetergroup", "updatemeasure", "updatemeasuregroup", "movemeter",
        "showmeter", "hidemeter", "togglemeter", "showmetergroup", "hidemetergroup", "togglemetergroup",
        "enablemeasure", "disablemeasure", "togglemeasure",
        "enablemeasuregroup", "disablemeasuregroup", "togglemeasuregroup",
        "pausemeasure", "unpausemeasure", "togglepausemeasure",
        "pausemeasuregroup", "unpausemeasuregroup", "togglepausemeasuregroup",
        "commandmeasure", "commandmeasuregroup", "pluginbang",
        "disablemouseaction", "clearmouseaction", "enablemouseaction", "togglemouseaction",
        "disablemouseactiongroup", "clearmouseactiongroup", "enablemouseactiongroup", "togglemouseactiongroup",
        "log",
    ]

    /// Rainmeter bangs that are accepted and have no effect, as on Windows 10 and later: the Aero blur bangs (manual,
    /// Blur: "will not work on Window 8.1 or Windows 10"; Rainmeter 5.0 requires Windows 10). They are not
    /// compatibility notes.
    static let noEffectBangs: Set<String> = ["showblur", "hideblur", "toggleblur", "addblur", "removeblur"]

    /// Performs one bang (arguments already resolved).
    ///
    /// Config argument (manual: "valid values are the config name of a currently loaded skin to be acted upon or
    /// * (asterisk) to act on all currently loaded skins. When optional and not supplied, the parameter defaults to
    /// the current config"): for the bangs the engine performs itself, a Config naming another skin forwards the
    /// bang (without that argument) through `SkinHost.skin(_:forward:toConfig:)`; `*` performs it here and forwards
    /// it with `*` for the other skins. All other bangs go to `SkinHost.skin(_:handle:)` unchanged (the host reads
    /// their Config itself); unsupported ones are listed in `issues`.
    public func perform(_ bang: Bang, from section: SkinSection? = nil) {
        assertOwned()
        beginWork()
        defer { endWork() }
        if let actionPolicy, !actionPolicy.skin(self, allows: bang) { return }
        if actionContext.depth == 0 && actionContext.updateDepth == 0 {
            environmentValid = false
        }
        withActionSequence { perform(bang, from: section, literalArguments: bang.literalArguments) }
        finishActionLayout()
    }

    /// `literalArguments`: indices of arguments written in `"""magic quotes"""`, which are "treated strictly
    /// literal" — no `(formula)` evaluation for `!SetVariable` / `!WriteKeyValue` / `!SetOption` values.
    func perform(_ bang: Bang, from section: SkinSection?, literalArguments: Set<Int>) {
        if bang.name.hasPrefix("skin:") {
            let sub = String(bang.name.dropFirst(5))
            if sub.contains(":"), let def = BangCatalog.definition(for: bang.name) {
                guard let target = def.configArgument(in: bang.args) else { return }
                let innerArgs = Array(bang.args.dropFirst())
                let innerLiteral = Set(literalArguments.compactMap { $0 > 0 ? $0 - 1 : nil })
                let innerBang = Bang(name: sub, args: innerArgs, literalArguments: innerLiteral)
                if !isOwnConfig(target) {
                    if target == "*" {
                        perform(innerBang, from: nil, literalArguments: innerLiteral)
                        host?.skin(self, forward: innerBang, toConfig: "*")
                    } else {
                        host?.skin(self, forward: innerBang, toConfig: target)
                    }
                } else {
                    perform(innerBang, from: section, literalArguments: innerLiteral)
                }
                return
            }
        }
        if let unwrapped = Skin.unwrapSkinBang(bang, literal: literalArguments) {
            perform(unwrapped, from: section, literalArguments: unwrapped.literalArguments)
            return
        }
        if bang.name.hasPrefix("textedit:"), performTextEditBang(bang, from: section, literal: literalArguments) {
            return
        }
        if let translated = translateNamespacedMeasureBang(bang, from: section) {
            if let configTarget = translated.configTarget, !isOwnConfig(configTarget) {
                let forwarded = Bang(name: bang.name, args: translated.localArgs,
                                     literalArguments: literalArguments.filter { translated.localArgs.indices.contains($0) })
                if configTarget == "*" {
                    commandMeasure(translated.target, translated.command, expectedNamespace: translated.namespace)
                    host?.skin(self, forward: forwarded, toConfig: "*")
                } else {
                    host?.skin(self, forward: forwarded, toConfig: configTarget)
                }
            } else {
                commandMeasure(translated.target, translated.command, expectedNamespace: translated.namespace)
            }
            return
        }
        if Skin.noEffectBangs.contains(bang.name) { return }
        guard Skin.localBangs.contains(bang.name) else {
            if bang.name != "delay" { forwardToHost(evaluatedHostBang(bang, literal: literalArguments)) }
            return
        }
        var args = bang.args
        // 2-argument `!SetOption Option Value` omits the Section parameter when called from within a section, so its
        // arguments do not contain a Config parameter.
        let isTwoArgSetOption = bang.name == "setoption" && args.count == 2 && section != nil
        if !isTwoArgSetOption,
           let definition = BangCatalog.definition(for: bang.name),
           let configIndex = definition.configParameterIndex {
            let target = definition.configArgument(in: args)
            if args.count > configIndex { args = Array(args.prefix(configIndex)) }
            if let target, !isOwnConfig(target) {
                let rawLocal = Bang(name: bang.name, args: args,
                                    literalArguments: literalArguments.filter { args.indices.contains($0) })
                let forwardBang = bang.name == "forceenablevisiblemode"
                    ? evaluatedHostBang(rawLocal, literal: rawLocal.literalArguments)
                    : rawLocal
                if target == "*" {
                    performLocally(rawLocal, from: section, literal: literalArguments)
                    host?.skin(self, forward: forwardBang, toConfig: "*")
                } else {
                    host?.skin(self, forward: forwardBang, toConfig: target)
                }
                return
            }
        }
        performLocally(Bang(name: bang.name, args: args,
                           literalArguments: literalArguments.filter { args.indices.contains($0) }),
                       from: section, literal: literalArguments)
    }

    private static func unwrapSkinBang(_ bang: Bang, literal: Set<Int>) -> Bang? {
        guard bang.name.hasPrefix("skin:"), BangCatalog.isKnown(bang.name) else { return nil }
        let sub = String(bang.name.dropFirst(5))
        let aliases = ["load": "activateconfig", "unload": "deactivateconfig", "toggle": "toggleconfig", "edit": "editskin"]
        if let name = aliases[sub] {
            return Bang(name: name, args: bang.args, literalArguments: literal)
        }
        var args = bang.args
        var reorderedLiteral = literal
        if let index = BangCatalog.definition(for: sub)?.suppliedConfigParameterIndex(argumentCount: args.count), index > 0 {
            let target = args.removeFirst()
            args.insert(target, at: index)
            reorderedLiteral = Set(literal.compactMap { position in
                guard bang.args.indices.contains(position) else { return nil }
                if position == 0 { return index }
                let payloadIndex = position - 1
                return payloadIndex >= index ? payloadIndex + 1 : payloadIndex
            })
        }
        return Bang(name: sub, args: args, literalArguments: reorderedLiteral)
    }

    /// Translates Rainmeter 5.0 colon-namespaced measure/plugin bangs (`!Loop:Reset`, `!WebParser:Refetch`, etc.)
    /// into `!CommandMeasure` parameters.
    private func translateNamespacedMeasureBang(_ bang: Bang, from section: SkinSection?)
        -> (namespace: String, target: String, command: String, localArgs: [String], configTarget: String?)? {
        guard bang.name.contains(":"), !bang.name.hasPrefix("skin:"),
              let definition = BangCatalog.definition(for: bang.name),
              definition.category == .measure else { return nil }
        let parts = bang.name.split(separator: ":", maxSplits: 1)
        guard parts.count == 2 else { return nil }
        let ns = String(parts[0]), action = String(parts[1])
        let configTarget = definition.configArgument(in: bang.args)
        var args = bang.args
        if let configIndex = definition.configParameterIndex, args.count > configIndex {
            args = Array(args.prefix(configIndex))
        }
        let localArgs = args
        if let current = section as? Measure, namespace(ns, matches: current),
           let payloadCount = Skin.namespacedPayloadCounts[bang.name], args.count == payloadCount {
            let hasSelector: Bool
            if payloadCount == 0 {
                hasSelector = false
            } else if let first = args.first {
                hasSelector = (first == "*" || Skin.groupTarget(in: first) != nil)
            } else {
                hasSelector = false
            }
            if !hasSelector {
                args.insert(current.name, at: 0)
            }
        }
        let target = args.first ?? ""
        let extra = args.dropFirst().joined(separator: " ").trimmingCharacters(in: .whitespaces)
        func withExtra(_ base: String) -> String { extra.isEmpty ? base : "\(base) \(extra)" }
        let command: String
        switch (ns, action) {
        case ("loop", "reset"): command = "Reset"
        case ("actiontimer", "execute"): command = withExtra("Execute")
        case ("actiontimer", "stop"): command = withExtra("Stop")
        case ("runcommand", "run"): command = "Run"
        case ("runcommand", "close"): command = "Close"
        case ("runcommand", "kill"): command = "Kill"
        case ("webparser", "refetch"), ("webparser", "updatedata"): command = "Refetch"
        case ("webparser", "clearresults"), ("webparser", "resetdata"): command = "ClearResults"
        case ("recyclemanager", "emptybin"): command = "EmptyBin"
        case ("recyclemanager", "emptybinsilent"): command = "EmptyBinSilent"
        case ("recyclemanager", "openbin"): command = "OpenBin"
        case ("audio", "setvolume"): command = withExtra("NamespacedSetVolume")
        case ("audio", "changevolume"): command = withExtra("ChangeVolume")
        case ("audio", "setoutputindex"): command = withExtra("SetOutputIndex")
        case ("audio", "mute"): command = "Mute"
        case ("audio", "unmute"): command = "Unmute"
        case ("audio", "togglemute"): command = "ToggleMute"
        case ("nowplaying", "play"): command = "Play"
        case ("nowplaying", "pause"): command = "Pause"
        case ("nowplaying", "playpause"), ("nowplaying", "toggleplay"): command = "PlayPause"
        case ("nowplaying", "stop"): command = "Stop"
        case ("nowplaying", "next"): command = "Next"
        case ("nowplaying", "previous"): command = "Previous"
        case ("nowplaying", "openplayer"): command = "OpenPlayer"
        case ("nowplaying", "closeplayer"): command = "ClosePlayer"
        case ("nowplaying", "toggleplayer"): command = "TogglePlayer"
        case ("nowplaying", "setposition"): command = withExtra("SetPosition")
        case ("nowplaying", "setrating"): command = withExtra("SetRating")
        case ("nowplaying", "setshuffle"): command = withExtra("SetShuffle")
        case ("nowplaying", "setrepeat"): command = withExtra("SetRepeat")
        case ("nowplaying", "setvolume"): command = withExtra("SetVolume")
        case ("mouse", "startcapture"): command = "StartCapture"
        case ("mouse", "stopcapture"): command = "StopCapture"
        case ("windowmessage", "send"): command = withExtra("SendMessage")
        default: return nil
        }
        return (ns, target, command, localArgs, configTarget)
    }

    private static let namespacedPayloadCounts: [String: Int] = [
        "loop:reset": 0,
        "actiontimer:execute": 1, "actiontimer:stop": 1,
        "runcommand:run": 0, "runcommand:close": 0, "runcommand:kill": 0,
        "webparser:refetch": 0, "webparser:clearresults": 0,
        "webparser:updatedata": 0, "webparser:resetdata": 0,
        "recyclemanager:emptybin": 0, "recyclemanager:emptybinsilent": 0, "recyclemanager:openbin": 0,
        "audio:setvolume": 1, "audio:changevolume": 1, "audio:setoutputindex": 1,
        "audio:mute": 0, "audio:unmute": 0, "audio:togglemute": 0,
        "nowplaying:play": 0, "nowplaying:pause": 0, "nowplaying:playpause": 0, "nowplaying:toggleplay": 0,
        "nowplaying:stop": 0,
        "nowplaying:next": 0, "nowplaying:previous": 0, "nowplaying:openplayer": 0,
        "nowplaying:closeplayer": 0, "nowplaying:toggleplayer": 0,
        "nowplaying:setposition": 1, "nowplaying:setrating": 1, "nowplaying:setshuffle": 1,
        "nowplaying:setrepeat": 1, "nowplaying:setvolume": 1,
        "mouse:startcapture": 0, "mouse:stopcapture": 0,
        "windowmessage:send": 3,
    ]

    private func namespace(_ namespace: String, matches measure: Measure) -> Bool {
        let type = MeasureRegistry.normalizedPluginName(measure.type)
        switch namespace {
        case "audio": return ["audio", "win7audio", "win7audioplugin"].contains(type)
        case "windowmessage": return ["windowmessage", "windowmessageplugin"].contains(type)
        default: return type == namespace
        }
    }

    /// Executes `!TextEdit:` meter bangs (`Focus`, `Dismiss`, `Submit`, `Clear`, `Reset`, `SetText`, `ScrollByLine`,
    /// `ResetScroll`, `SelectAll`, `Select`). Returns true when the subcommand is a `TextEdit` meter bang.
    private func performTextEditBang(_ bang: Bang, from section: SkinSection?, literal: Set<Int>) -> Bool {
        let sub = String(bang.name.dropFirst("textedit:".count)).lowercased()
        let validSubs: Set<String> = [
            "focus", "dismiss", "submit", "clear", "reset", "settext",
            "scrollbyline", "resetscroll", "selectall", "select",
        ]
        guard validSubs.contains(sub) else { return false }
        let a = bang.args
        func evalArg(_ i: Int) -> String {
            guard i < a.count else { return "" }
            return literal.contains(i) ? a[i] : evaluatedValue(a[i])
        }
        func isMeterTarget(_ s: String) -> Bool {
            let t = s.trimmingCharacters(in: .whitespaces)
            return t == "*" || Skin.groupTarget(in: t) != nil || meter(named: t) is TextEditMeter
        }
        func resolveTargets(_ rawName: String) -> [TextEditMeter] {
            let trimmed = rawName.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                if let current = section as? TextEditMeter { return [current] }
                let all = meters.compactMap { $0 as? TextEditMeter }
                if sub == "dismiss" { return all.filter(\.isFocused) }
                return all.count == 1 ? all : []
            }
            return meters(matching: trimmed).compactMap { $0 as? TextEditMeter }
        }

        var meterName = ""
        var configTarget: String?
        switch sub {
        case "focus", "dismiss", "submit", "clear", "reset", "resetscroll", "selectall":
            if a.count >= 1 { meterName = a[0] }
            if a.count >= 2 { configTarget = a[1].trimmingCharacters(in: .whitespaces) }
            if let cfg = configTarget, !cfg.isEmpty, !isOwnConfig(cfg) {
                let forwarded = Bang(name: bang.name, args: [meterName],
                                     literalArguments: literal.intersection([0]))
                if cfg == "*" {
                    _ = performTextEditBang(forwarded, from: section, literal: forwarded.literalArguments)
                    host?.skin(self, forward: forwarded, toConfig: "*")
                } else {
                    host?.skin(self, forward: forwarded, toConfig: cfg)
                }
                return true
            }
            let targets = resolveTargets(meterName)
            for m in targets {
                switch sub {
                case "focus": m.focus()
                case "dismiss": m.dismiss()
                case "submit": m.submit()
                case "clear": m.clear()
                case "reset": m.reset()
                case "resetscroll": m.resetScroll()
                case "selectall": m.selectAll()
                default: break
                }
                if closed { return true }
            }
            if !targets.isEmpty {
                layoutPending = true
                needsDisplay()
            }
        case "settext", "scrollbyline":
            let valueIndex: Int
            if a.count <= 1 {
                meterName = ""
                valueIndex = 0
            } else if a.count == 2 {
                if isMeterTarget(a[0]) || !(section is TextEditMeter) {
                    meterName = a[0]
                    valueIndex = 1
                } else {
                    meterName = section?.name ?? ""
                    valueIndex = 0
                    configTarget = a[1].trimmingCharacters(in: .whitespaces)
                }
            } else {
                meterName = a[0]
                valueIndex = 1
                configTarget = a[2].trimmingCharacters(in: .whitespaces)
            }
            let val = evalArg(valueIndex)
            if let cfg = configTarget, !cfg.isEmpty, !isOwnConfig(cfg) {
                var forwardedLiteral = Set<Int>()
                if valueIndex == 1, literal.contains(0) { forwardedLiteral.insert(0) }
                if literal.contains(valueIndex) { forwardedLiteral.insert(1) }
                let forwarded = Bang(name: bang.name, args: [meterName, val], literalArguments: forwardedLiteral)
                if cfg == "*" {
                    _ = performTextEditBang(forwarded, from: section, literal: forwarded.literalArguments)
                    host?.skin(self, forward: forwarded, toConfig: "*")
                } else {
                    host?.skin(self, forward: forwarded, toConfig: cfg)
                }
                return true
            }
            let targets = resolveTargets(meterName)
            for m in targets {
                if sub == "settext" {
                    m.setText(val)
                } else if let lines = OptionValue.int(val) {
                    m.scrollByLine(lines)
                }
            }
            if !targets.isEmpty {
                layoutPending = true
                needsDisplay()
            }
        case "select":
            let startIdx: Int
            let lenIdx: Int
            if a.count <= 2 {
                meterName = ""
                startIdx = 0
                lenIdx = 1
            } else if a.count == 3 {
                if isMeterTarget(a[0]) || !(section is TextEditMeter) {
                    meterName = a[0]
                    startIdx = 1
                    lenIdx = 2
                } else {
                    meterName = section?.name ?? ""
                    startIdx = 0
                    lenIdx = 1
                    configTarget = a[2].trimmingCharacters(in: .whitespaces)
                }
            } else {
                meterName = a[0]
                startIdx = 1
                lenIdx = 2
                configTarget = a[3].trimmingCharacters(in: .whitespaces)
            }
            let startStr = evalArg(startIdx)
            let lenStr = evalArg(lenIdx)
            if let cfg = configTarget, !cfg.isEmpty, !isOwnConfig(cfg) {
                var forwardedLiteral = Set<Int>()
                if startIdx == 1, literal.contains(0) { forwardedLiteral.insert(0) }
                if literal.contains(startIdx) { forwardedLiteral.insert(1) }
                if literal.contains(lenIdx) { forwardedLiteral.insert(2) }
                let forwarded = Bang(name: bang.name, args: [meterName, startStr, lenStr], literalArguments: forwardedLiteral)
                if cfg == "*" {
                    _ = performTextEditBang(forwarded, from: section, literal: forwarded.literalArguments)
                    host?.skin(self, forward: forwarded, toConfig: "*")
                } else {
                    host?.skin(self, forward: forwarded, toConfig: cfg)
                }
                return true
            }
            let startVal = OptionValue.int(startStr) ?? 0
            let lenVal = OptionValue.int(lenStr) ?? 0
            let targets = resolveTargets(meterName)
            for m in targets {
                m.select(start: startVal, length: lenVal)
            }
            if !targets.isEmpty { needsDisplay() }
        default:
            break
        }
        return true
    }

    private func isOwnConfig(_ name: String) -> Bool {
        let normalized = name.replacingOccurrences(of: "/", with: "\\")
        return normalized.caseInsensitiveCompare(config) == .orderedSame
    }

    private func performLocally(_ bang: Bang, from section: SkinSection?, literal: Set<Int> = []) {
        let a = bang.args
        func arg(_ i: Int) -> String { i < a.count ? a[i] : "" }
        /// Argument `i` as a value: formulas evaluated unless magic-quoted.
        func valueArg(_ i: Int, _ evaluate: (String) -> String) -> String {
            literal.contains(i) ? arg(i) : evaluate(arg(i))
        }

        switch bang.name {
        case "setoption":
            if a.count == 2, let current = section {
                let v = Skin.readsMeasureNames(arg(0)) ? arg(1) : valueArg(1, bangFormulaValue)
                setOption(current, key: arg(0), value: v)
            } else {
                let targetName = arg(0).trimmingCharacters(in: .whitespaces)
                let v = Skin.readsMeasureNames(arg(1)) ? arg(2) : valueArg(2, bangFormulaValue)
                if targetName == "*" {
                    for s in (measures as [SkinSection] + meters as [SkinSection]) {
                        setOption(s, key: arg(1), value: v)
                    }
                } else if let group = Skin.groupTarget(in: targetName) {
                    for s in sections(inGroup: group) { setOption(s, key: arg(1), value: v) }
                } else if let s = self.section(named: targetName) {
                    setOption(s, key: arg(1), value: v)
                } else {
                    log("!SetOption: section [\(arg(0))] not found", level: .warning)
                }
            }
        case "setoptiongroup":
            let v = Skin.readsMeasureNames(arg(1)) ? arg(2) : valueArg(2, bangFormulaValue)
            for s in sections(inGroup: arg(0)) { setOption(s, key: arg(1), value: v) }
        case "setvariable":
            setVariable(arg(0), valueArg(1, evaluatedValue))
        case "writekeyvalue":
            writeKeyValue(section: arg(0), key: arg(1), value: valueArg(2, evaluatedValue), file: arg(3))
        case "update":
            update()
        case "redraw":
            redraw()
        case "setupdate":
            if let ms = OptionValue.int(valueArg(0, evaluatedValue)) {
                settings.update = ms < 0 ? -1 : max(ms, 16)
                noteSnapshotChange()
                _ = host?.skin(self, handle: Bang(name: "setupdate", args: [String(settings.update)]))
            }
        case "forceenablevisiblemode":
            let rawSetting = arg(0).trimmingCharacters(in: .whitespaces)
            func applySetting(_ text: String) {
                if let v = OptionValue.int(text) {
                    forceEnableVisibleMode = (v == -1) ? !forceEnableVisibleMode : (v != 0)
                } else {
                    forceEnableVisibleMode = true
                }
            }
            if a.count >= 2 {
                let configTarget = arg(1).trimmingCharacters(in: .whitespaces)
                let settingArg = valueArg(0, evaluatedValue).trimmingCharacters(in: .whitespaces)
                let payload = settingArg.isEmpty ? "1" : settingArg
                if !configTarget.isEmpty, !isOwnConfig(configTarget) {
                    let forwarded = Bang(name: "forceenablevisiblemode", args: [payload])
                    if configTarget == "*" {
                        applySetting(payload)
                        host?.skin(self, forward: forwarded, toConfig: "*")
                    } else {
                        host?.skin(self, forward: forwarded, toConfig: configTarget)
                    }
                    return
                }
                applySetting(payload)
            } else if rawSetting.isEmpty {
                forceEnableVisibleMode = true
            } else if let v = Formula.withLookup({ self.formulaValue(of: $0, from: section) },
                                                 { OptionValue.int(literal.contains(0) ? rawSetting : valueArg(0, evaluatedValue)) }) {
                forceEnableVisibleMode = (v == -1) ? !forceEnableVisibleMode : (v != 0)
            } else if !isOwnConfig(rawSetting) {
                let forwarded = Bang(name: "forceenablevisiblemode", args: ["1"])
                if rawSetting == "*" {
                    forceEnableVisibleMode = true
                    host?.skin(self, forward: forwarded, toConfig: "*")
                } else {
                    host?.skin(self, forward: forwarded, toConfig: rawSetting)
                }
                return
            } else {
                forceEnableVisibleMode = true
            }
            _ = host?.skin(self, handle: Bang(name: "forceenablevisiblemode",
                                              args: [forceEnableVisibleMode ? "1" : "0"]))
        case "setzoomfactor":
            if let value = applyZoomCommand(valueArg(0, evaluatedValue)) {
                _ = host?.skin(self, handle: Bang(name: "setzoomfactor", args: [value]))
            }
        case "setzoomfactorgroup":
            let value = valueArg(0, evaluatedValue)
            if isInSkinGroup(arg(1)) { _ = applyZoomCommand(value) }
            _ = host?.skin(self, handle: Bang(name: "setzoomfactorgroup", args: [value, arg(1)]))
        case "updatemeter":
            updateMetersNow(meters(matching: arg(0)))
        case "updatemetergroup":
            updateMetersNow(meters.filter { $0.isInGroup(arg(0)) })
        case "updatemeasure":
            measures(matching: arg(0)).forEach(updateMeasureNow)
        case "updatemeasuregroup":
            measures.filter { $0.isInGroup(arg(0)) }.forEach(updateMeasureNow)
        case "movemeter":
            let targets = meters(matching: arg(2))
            if !targets.isEmpty {
                let xVal = evaluatedCoordinateArg(valueArg(0, { $0 }), literal: literal.contains(0))
                    .trimmingCharacters(in: .whitespaces)
                let yVal = evaluatedCoordinateArg(valueArg(1, { $0 }), literal: literal.contains(1))
                    .trimmingCharacters(in: .whitespaces)
                for m in targets {
                    m.overrides["x"] = xVal
                    m.overrides["y"] = yVal
                    m.needsOptionRead = true
                    m.readOptionsIfNeeded()
                }
                layout()
                // "The size of the skin window is re-evaluated after the meter is moved."
                updateSize(force: true)
                needsDisplay()
            } else {
                log("!MoveMeter: meter [\(arg(2))] not found", level: .warning)
            }
        case "showmeter": meters(matching: arg(0)).forEach { $0.setHidden(false) }
        case "hidemeter": meters(matching: arg(0)).forEach { $0.setHidden(true) }
        case "togglemeter": meters(matching: arg(0)).forEach { $0.setHidden(!$0.hidden) }
        case "showmetergroup": meters.filter { $0.isInGroup(arg(0)) }.forEach { $0.setHidden(false) }
        case "hidemetergroup": meters.filter { $0.isInGroup(arg(0)) }.forEach { $0.setHidden(true) }
        case "togglemetergroup": meters.filter { $0.isInGroup(arg(0)) }.forEach { $0.setHidden(!$0.hidden) }
        case "enablemeasure": measures(matching: arg(0)).forEach { $0.setDisabled(false) }
        case "disablemeasure": measures(matching: arg(0)).forEach { $0.setDisabled(true) }
        case "togglemeasure": measures(matching: arg(0)).forEach { $0.setDisabled(!$0.disabled) }
        case "enablemeasuregroup": measures.filter { $0.isInGroup(arg(0)) }.forEach { $0.setDisabled(false) }
        case "disablemeasuregroup": measures.filter { $0.isInGroup(arg(0)) }.forEach { $0.setDisabled(true) }
        case "togglemeasuregroup": measures.filter { $0.isInGroup(arg(0)) }.forEach { $0.setDisabled(!$0.disabled) }
        case "pausemeasure": measures(matching: arg(0)).forEach { $0.setPaused(true) }
        case "unpausemeasure": measures(matching: arg(0)).forEach { $0.setPaused(false) }
        case "togglepausemeasure": measures(matching: arg(0)).forEach { $0.setPaused(!$0.paused) }
        case "pausemeasuregroup": measures.filter { $0.isInGroup(arg(0)) }.forEach { $0.setPaused(true) }
        case "unpausemeasuregroup": measures.filter { $0.isInGroup(arg(0)) }.forEach { $0.setPaused(false) }
        case "togglepausemeasuregroup": measures.filter { $0.isInGroup(arg(0)) }.forEach { $0.setPaused(!$0.paused) }
        case "commandmeasure":
            commandMeasure(arg(0), arg(1))
        case "commandmeasuregroup":
            measures.filter { $0.isInGroup(arg(0)) }.forEach { $0.execute(command: arg(1)) }
        case "pluginbang":
            // Deprecated form of !CommandMeasure; also written as one argument "Measure Arguments".
            if a.count >= 2 {
                commandMeasure(arg(0), arg(1))
            } else {
                let parts = arg(0).trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1)
                commandMeasure(parts.first.map(String.init) ?? "", parts.count > 1 ? String(parts[1]) : "")
            }
        case "disablemouseaction", "clearmouseaction", "enablemouseaction", "togglemouseaction":
            let targets: [SkinSection]
            let name = arg(0).trimmingCharacters(in: .whitespaces)
            if name == "*" {
                targets = meters
            } else if let group = Skin.groupTarget(in: name) {
                targets = meters.filter { $0.isInGroup(group) }
            } else if let s = self.section(named: name), s is Meter || s is RainmeterSection {
                targets = [s]
            } else {
                log("!\(bang.name): meter [\(name)] not found", level: .warning)
                targets = []
            }
            setMouseActions(bang.name, targets: targets, actions: arg(1))
        case "disablemouseactiongroup", "clearmouseactiongroup", "enablemouseactiongroup", "togglemouseactiongroup":
            setMouseActions(String(bang.name.dropLast("group".count)), targets: meters.filter { $0.isInGroup(arg(1)) },
                            actions: arg(0))
        case "log":
            let level: SkinLogLevel
            switch arg(1).trimmingCharacters(in: .whitespaces).lowercased() {
            case "warning": level = .warning
            case "error": level = .error
            case "debug": level = .debug
            default: level = .notice
            }
            log(arg(0), level: level)
        default:
            forwardToHost(bang)
        }
    }

    private func forwardToHost(_ bang: Bang) {
        guard let host else {
            recordUnsupportedHostBang(bang.name)
            return
        }
        if closed || pendingHostSuspensions >= Skin.maxPendingDelays {
            if closed {
                if host.skin(self, handle: bang) { environmentValid = false }
                return
            }
            logOnce("Too many pending host bang continuations; running remaining bangs without waiting", level: .warning)
            if host.skin(self, handle: bang) {
                environmentValid = false
            } else {
                recordUnsupportedHostBang(bang.name)
            }
            return
        }
        let scheduled = generation
        var wait: HostBangWait?
        var finished = false
        let outcome = host.skin(self, handle: bang) { [weak self] in
            guard !finished else { return }
            finished = true
            // An inline completion ran before the host returned its outcome; the caller just carries on.
            guard let self, let wait, !self.closed, self.generation == scheduled else { return }
            self.assertOwned()
            self.pendingHostSuspensions -= 1
            self.work {
                self.environmentValid = false
                wait.finishOne(on: self)
                self.finishActionLayout()
            }
        }
        switch outcome {
        case .unsupported:
            recordUnsupportedHostBang(bang.name)
        case .handled:
            environmentValid = false
        case .suspended:
            environmentValid = false
            if !finished {
                pendingHostSuspensions += 1
                wait = addHostWait()
            }
        }
    }

    private func recordUnsupportedHostBang(_ name: String) {
        // Once per bang name: an unsupported bang in OnUpdateAction would otherwise log on every update.
        if BangCatalog.isKnown(name) {
            addIssue("Bang !\(name) is not supported")
            logOnce("Unsupported bang: !\(name)", level: .warning)
        } else {
            // Not a Rainmeter bang (a typo): Rainmeter cannot run it either, so it is only logged.
            logOnce("Unknown bang: !\(name)", level: .warning)
        }
    }

    private func commandMeasure(_ name: String, _ command: String, expectedNamespace: String? = nil) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        func matchesExpected(_ measure: Measure) -> Bool {
            expectedNamespace.map { namespace($0, matches: measure) } ?? true
        }
        if trimmed == "*" {
            measures.filter(matchesExpected).forEach { $0.execute(command: command) }
            return
        }
        if let group = Skin.groupTarget(in: trimmed) {
            measures.filter { $0.isInGroup(group) && matchesExpected($0) }.forEach { $0.execute(command: command) }
            return
        }
        if let m = measure(named: trimmed) {
            if matchesExpected(m) {
                m.execute(command: command)
            } else if let ns = expectedNamespace {
                log("!\(ns): measure [\(name)] is not of type \(ns)", level: .warning)
            }
        } else {
            log("!CommandMeasure: measure [\(name)] not found", level: .warning)
        }
    }

    /// Evaluates parenthesized formulas (with measure and `[$Skin...]` lookup) in bang arguments that expect
    /// numbers or screen coordinates before forwarding to the window host or another config.
    private func evaluatedHostBang(_ bang: Bang, literal: Set<Int>) -> Bang {
        guard !bang.args.isEmpty else { return bang }
        var indices: [Int] = []
        var coordinateSuffixes = false
        switch bang.name {
        case "move": indices = [0, 1]
        case "setwindowposition":
            indices = bang.args.count >= 4 ? [0, 1, 2, 3] : [0, 1]
            coordinateSuffixes = true
        case "setanchor":
            indices = [0, 1]
            coordinateSuffixes = true
        case "zpos", "settransparency", "fadeduration", "setzoomfactor", "forceenablevisiblemode",
             "zposgroup", "settransparencygroup", "fadedurationgroup", "setzoomfactorgroup":
            indices = [0]
        default:
            return bang
        }
        var args = bang.args
        for i in indices where i < args.count && !literal.contains(i) {
            args[i] = coordinateSuffixes ? evaluatedCoordinateArg(args[i], literal: false) : evaluatedValue(args[i])
        }
        return Bang(name: bang.name, args: args, literalArguments: bang.literalArguments)
    }

    /// Evaluates a parenthesized formula even when followed by `r`/`R`/`b`/`B`/`%` or `@N` suffixes (coordinates).
    private func evaluatedCoordinateArg(_ raw: String, literal: Bool) -> String {
        guard !literal else { return raw }
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("(") else { return raw }
        var body = Substring(trimmed)
        var screenSuffix = ""
        if let at = body.lastIndex(of: "@") {
            let num = body[body.index(after: at)...].trimmingCharacters(in: .whitespaces)
            if let n = Int(num), (0...32).contains(n) {
                screenSuffix = "@\(n)"
                body = Substring(body[..<at]).trimmingCharacters(in: .whitespaces).dropFirst(0)
            }
        }
        var coordSuffix = ""
        for _ in 0..<2 {
            let trimmedBody = body.trimmingCharacters(in: .whitespaces)
            guard let last = trimmedBody.last else { break }
            let upper = last.uppercased()
            if last == "%" || upper == "R" || upper == "B" {
                coordSuffix = String(last) + coordSuffix
                body = Substring(trimmedBody.dropLast())
            } else {
                break
            }
        }
        let expr = body.trimmingCharacters(in: .whitespaces)
        guard expr.hasPrefix("("), expr.hasSuffix(")"),
              let evaluated = try? Formula.evaluate(expr, lookup: { self.formulaValue(of: $0, from: nil) }),
              evaluated.isFinite else {
            return raw
        }
        return NumberFormatting.plain(evaluated, maxDecimals: 10) + coordSuffix + screenSuffix
    }

    /// `!SetOption` / `SKIN:SetOption`: stored raw (the section resolves it when reading options, once, or every update when
    /// dynamic); "" removes the option. The `[Rainmeter]` section only accepts the context menu options.
    func setOption(_ section: SkinSection, key: String, value: String) {
        let lower = key.trimmingCharacters(in: .whitespaces).lowercased()
        guard !lower.isEmpty, lower != "meter", lower != "measure" else { return }
        if section is RainmeterSection {
            // The Mac-only glass options are read again at every redraw (`skinGlassOptions`).
            if Skin.skinGlassKeys.contains(lower) {
                section.overrides[lower] = value
                return
            }
            guard lower.hasPrefix("contexttitle") || lower.hasPrefix("contextaction") else {
                log("!SetOption cannot change \(key) in [Rainmeter] (only ContextTitle/ContextAction and MacGlass…)",
                    level: .warning)
                return
            }
            section.overrides[lower] = value
            settings.contextItems = contextMenuItems().filter { !$0.isSeparator }.map { ($0.title, $0.action) }
            variablesGeneration &+= 1
            return
        }
        section.overrides[lower] = value
        section.needsOptionRead = true
        // A !SetOption of Hidden / Disabled / Paused applies even when the text equals the previous one
        // (history: "!SetOption: Changed to work with X, Y, and Hidden on meters").
        switch lower {
        case "hidden": (section as? Meter)?.lastHiddenOption = nil
        case "disabled": (section as? Measure)?.lastDisabledOption = nil
        case "paused": (section as? Measure)?.lastPausedOption = nil
        default: break
        }
    }

    func setOption(named targetName: String, key: String, value: String, fallbackSection: SkinSection? = nil) {
        let trimmed = targetName.trimmingCharacters(in: .whitespaces)
        if trimmed == "*" {
            for s in (measures as [SkinSection] + meters as [SkinSection]) {
                setOption(s, key: key, value: value)
            }
        } else if let group = Skin.groupTarget(in: trimmed) {
            for s in sections(inGroup: group) { setOption(s, key: key, value: value) }
        } else if let s = self.section(named: trimmed) {
            setOption(s, key: key, value: value)
        } else if let fb = fallbackSection, fb.name.caseInsensitiveCompare(trimmed) == .orderedSame {
            setOption(fb, key: key, value: value)
        } else {
            log("!SetOption: section [\(targetName)] not found", level: .warning)
        }
    }

    func setOptionGroup(_ group: String, key: String, value: String) {
        for s in sections(inGroup: group) { setOption(s, key: key, value: value) }
    }

    /// The `[Rainmeter]` options `!SetOption` may change besides the context menu (lowercased).
    static let skinGlassKeys: Set<String> = ["macglass", "macglasscornerradius", "macglasstint"]

    /// Options whose formulas use measure names themselves, "always dynamic" (Calc `Formula`, `IfCondition`N):
    /// `!SetOption` stores them as written — evaluating `(MeasureCPU * 2)` at bang time would freeze the Calc at
    /// the value the measure had when the bang ran.
    static func readsMeasureNames(_ option: String) -> Bool {
        let key = option.trimmingCharacters(in: .whitespaces).lowercased()
        if key == "formula" { return true }
        guard key.hasPrefix("ifcondition") else { return false }
        return key.dropFirst("ifcondition".count).allSatisfy(\.isNumber)
    }

    /// Manual (Dynamic cheat sheet): "Measures in a (formula) … used in any Bang do not require DynamicVariables".
    /// A `!SetOption` value that is one parenthesized formula naming measures (or `$Skin…` / `$Display…`) is evaluated
    /// now, with their current values; any other value is stored as written.
    private func bangFormulaValue(_ value: String) -> String {
        let t = value.trimmingCharacters(in: .whitespaces)
        guard t.hasPrefix("("), t.hasSuffix(")"), let compiled = try? Formula.compile(t),
              !compiled.identifiers.isEmpty,
              compiled.identifiers.allSatisfy({
                  measureIndex[$0.lowercased()] != nil || skinOrDisplayNumericEntry($0) != nil
              }),
              let n = try? compiled.evaluate({ self.formulaValue(of: $0, from: nil) }) else { return value }
        return NumberFormatting.plain(n, maxDecimals: 10)
    }

    /// `!SetVariable` / `!WriteKeyValue` values: "Formulas must be enclosed in parentheses with the entire parameter
    /// enclosed in quotes if there are spaces" — a value that is one parenthesized formula is evaluated (measure
    /// names allowed) and stored as a number (up to 10 decimals, trailing zeros removed); anything else, including
    /// a formula that fails, is stored as written.
    private func evaluatedValue(_ value: String) -> String {
        let t = value.trimmingCharacters(in: .whitespaces)
        guard t.hasPrefix("("), t.hasSuffix(")"),
              let n = try? Formula.evaluate(t, lookup: { self.formulaValue(of: $0, from: nil) }) else { return value }
        return NumberFormatting.plain(n, maxDecimals: 10)
    }

    /// `!WriteKeyValue Section Key Value [FilePath]`: FilePath defaults to the current skin file; relative paths are
    /// relative to the skin folder; "The file must exist and must be located under either #SKINSPATH# or
    /// #SETTINGSPATH#."
    private func writeKeyValue(section: String, key: String, value: String, file: String) {
        let trimmed = file.trimmingCharacters(in: .whitespaces)
        let url = trimmed.isEmpty ? fileURL : URL(fileURLWithPath: absolutePath(trimmed))
        let roots = [skinsDirectory, URL(fileURLWithPath: currentEnvironment().settingsPath, isDirectory: true)]
        guard IniWriter.isPathAllowed(url, roots: roots) else {
            log("!WriteKeyValue: \(url.path) is not under #SKINSPATH# or #SETTINGSPATH#", level: .error)
            return
        }
        do {
            // For real, or into a recording's copy of the file.
            try sideEffects.writeKeyValue(value, key: key, section: section, fileURL: url)
            keyValueWrites += 1
        } catch {
            log("!WriteKeyValue: \(error)", level: .error)
        }
    }

    private func setMouseActions(_ bangName: String, targets: [SkinSection], actions: String) {
        let kinds = BangCatalog.mouseActions(in: actions).compactMap(MouseEventKind.init(rawValue:))
        if kinds.isEmpty { log("!\(bangName): no valid mouse action in \"\(actions)\"", level: .warning) }
        for target in targets {
            for kind in kinds {
                switch bangName {
                case "disablemouseaction": target.setMouseActionState(kind, .disabled)
                case "clearmouseaction": target.setMouseActionState(kind, .cleared)
                case "enablemouseaction": target.setMouseActionState(kind, .enabled)
                default: target.toggleMouseActionState(kind)
                }
            }
        }
    }

    private static func groupTarget(in text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard trimmed.lowercased().hasPrefix("group=") else { return nil }
        return String(trimmed.dropFirst("group=".count)).trimmingCharacters(in: .whitespaces)
    }

    private func sections(inGroup group: String) -> [SkinSection] {
        let selector = Skin.groupTarget(in: group) ?? group
        return (measures as [SkinSection] + meters as [SkinSection]).filter { $0.isInGroup(selector) }
    }

    private func meters(matching name: String) -> [Meter] {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed == "*" { return meters }
        if let group = Skin.groupTarget(in: trimmed) {
            return meters.filter { $0.isInGroup(group) }
        }
        return meter(named: trimmed).map { [$0] } ?? []
    }

    private func measures(matching name: String) -> [Measure] {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed == "*" { return measures }
        if let group = Skin.groupTarget(in: trimmed) {
            return measures.filter { $0.isInGroup(group) }
        }
        return measure(named: trimmed).map { [$0] } ?? []
    }

    // MARK: Context menu

    /// Custom context menu items (`ContextTitle`, `ContextTitle2`… with `ContextAction`…), read now: "Variables in
    /// ContextTitleN are always dynamic. Variable values are read at the time the context menu is opened", and
    /// `!SetOption Rainmeter ContextTitle …` may change them. Rules: at most 25 items; a title over 30 characters is
    /// truncated with `...`; when more than 3 titles are given, a title of only dashes is a separator; a title
    /// without its action (or a blank title) is invalid and ends the list.
    public func contextMenuItems() -> [ContextMenuItem] {
        assertOwned()
        guard let root = rainmeterSection else { return [] }
        var titles: [String] = []
        for i in 1...25 {
            guard let raw = root.rawOption(i == 1 ? "ContextTitle" : "ContextTitle\(i)") else { break }
            let title = resolve(raw, in: root, sectionVariables: true).trimmingCharacters(in: .whitespaces)
            if title.isEmpty { break }
            titles.append(title)
        }
        var items: [ContextMenuItem] = []
        for (offset, title) in titles.enumerated() {
            let i = offset + 1
            let action = root.actionOption(i == 1 ? "ContextAction" : "ContextAction\(i)")
            if titles.count > 3, title.allSatisfy({ $0 == "-" }) {
                items.append(ContextMenuItem(title: "-", action: "", isSeparator: true))
                continue
            }
            if action.trimmingCharacters(in: .whitespaces).isEmpty { break }
            let shown = title.count > 30 ? String(title.prefix(30)) + "..." : title
            items.append(ContextMenuItem(title: shown, action: action))
        }
        return items
    }

    // MARK: Input another instance follows

    /// Tells `inputMirror` of an input the skin took (not once it was closed: the input refreshed or unloaded it).
    private func mirror(_ input: SkinInput) {
        guard !closed, let inputMirror else { return }
        inputMirror(input)
    }

    /// Runs an action for the person using the skin (a context menu item, a plugin's result of what they typed) from
    /// `section`, and tells `inputMirror`.
    public func executeInput(_ actionText: String, from section: SkinSection?) {
        execute(actionText, from: section)
        mirror(.action(actionText, section: section?.name))
    }

    /// Performs a bang another widget sent (`!SetVariable V 1 "This\Config"`), and tells `inputMirror`.
    public func performSent(_ bang: Bang) {
        perform(bang)
        mirror(.bang(bang))
    }

    /// Takes an input another instance of the same widget took (`inputMirror`), as if it came here: this instance
    /// follows what that one shows. What it may do of the actions that run is up to its `actionPolicy`.
    public func replay(_ input: SkinInput) {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed else { return }
        switch input {
        case .mouse(let kind, let x, let y): mouseEvent(kind, x: x, y: y)
        case .textEditMouseDown(let x, let y, let extending):
            mouseEvent(.leftDown, x: x, y: y, extendingTextSelection: extending)
        case .textEditSelection(let phase, let x, let y): textEditSelection(phase, x: x, y: y)
        case .textEditKey(let key): keyEvent(key)
        case .textEditPaste(let value): textEditPaste(value)
        case .textEditCut: _ = textEditClipboard(cut: true)
        case .moved(let x, let y): mouseMoved(x: x, y: y)
        case .exited: mouseExited()
        case .pressCancelled: cancelMousePress()
        case .pointer(let event, let x, let y): pointerEvent(event, x: x, y: y)
        case .action(let text, let name): execute(text, from: name.flatMap { section(named: $0) })
        case .bang(let bang): perform(bang)
        }
    }

    // MARK: Mouse

    /// Topmost visible meter under the point that defines `kind` (nil → skin-level action). A disabled action
    /// still catches the event; a cleared one lets it through.
    public func meter(at x: Double, _ y: Double, handling kind: MouseEventKind) -> Meter? {
        meters.last { $0.effectiveMouseAction(kind) != nil && $0.isHit(x: x, y: y) }
    }

    /// Dispatches a mouse action at a point. Returns true when some action ran (or a disabled action caught it).
    /// "Actions defined for a meter will override actions defined in the [Rainmeter] section."
    ///
    /// Meters are tried top-down (last in the file first) where `Meter.isHit` holds, so the empty space around a
    /// Shape lets the meter underneath get the event. A meter that handles the mouse itself (Button) gets the event
    /// first (a Button ignores its transparent pixels); when it does not consume it, its own mouse action (if any)
    /// runs, otherwise the search goes on below it — so a transparent pixel of a Button without a mouse action for
    /// the event lets the Button underneath get the click.
    ///
    /// Mouse capture: the self-handling meter pressed by a `.leftDown` gets the matching `.leftUp` even when the
    /// button is released outside it. Released where it is not hit (`isHit(precise: true)`: outside its pixels, or
    /// it or its container was hidden meanwhile, or its container masks it there), it only returns to normal
    /// (`mouseHover(inside: false)`) and runs nothing; see also `cancelMousePress()`.
    @discardableResult
    public func mouseEvent(_ kind: MouseEventKind, x: Double, y: Double) -> Bool {
        assertOwned()
        return mouseEvent(kind, x: x, y: y, extendingTextSelection: false)
    }

    /// The native input view supplies Shift selection separately from ordinary skin mouse actions.
    @discardableResult
    public func mouseEvent(_ kind: MouseEventKind, x: Double, y: Double, extendingTextSelection: Bool) -> Bool {
        assertOwned()
        beginWork()
        defer { endWork() }
        defer {
            if kind == .leftDown && extendingTextSelection { mirror(.textEditMouseDown(x: x, y: y, extending: true)) }
            else { mirror(.mouse(kind, x: x, y: y)) }
        }
        environmentValid = false
        var changedTextEdit = false
        defer {
            if changedTextEdit, !closed { layout(); updateSize(force: true); needsDisplay() }
        }
        if kind == .leftDown {
            for case let m as TextEditMeter in meters where m.isFocused && !m.isHit(x: x, y: y) {
                m.dismiss()
                changedTextEdit = true
                if closed { return true }
            }
        }
        var alreadyNotified: Meter?
        if kind == .leftUp, let captured = pressedMeter {
            pressedMeter = nil
            alreadyNotified = captured
            if captured is TextEditMeter { changedTextEdit = true }
            if captured.isHit(x: x, y: y, precise: true) {
                if captured.handleMouse(.leftUp, x: x, y: y) { return true }
            } else {
                (captured as? TextEditMeter)?.endSelection()
                captured.mouseHover(inside: false, x: x, y: y)
            }
            if closed { return true }
        }
        for m in meters.reversed() where m.isHit(x: x, y: y) {
            let selfHandling = m.handlesMouseItself && m !== alreadyNotified
            if selfHandling {
                let consumed: Bool
                if let text = m as? TextEditMeter {
                    changedTextEdit = true
                    consumed = text.handleMouse(kind, x: x, y: y, extendingSelection: extendingTextSelection)
                } else { consumed = m.handleMouse(kind, x: x, y: y) }
                if closed { return true }
                if consumed {
                    if kind == .leftDown { pressedMeter = m }
                    return true
                }
            }
            if let action = m.effectiveMouseAction(kind) {
                // A Button with its own LeftMouseDownAction is pressed too (it leaves the event to the action) — when
                // the press is on its pixels, not only in its frame.
                if selfHandling && kind == .leftDown && m.isHit(x: x, y: y, precise: true) { pressedMeter = m }
                if !action.isEmpty { withMouse(x: x, y: y, in: m.frame) { execute(action, from: m) } }
                return true
            }
        }
        if let root = rainmeterSection, let action = root.effectiveMouseAction(kind) {
            if !action.isEmpty {
                withMouse(x: x, y: y, in: SkinRect(width: width, height: height)) { execute(action, from: root) }
            }
            return true
        }
        return false
    }

    /// The host calls this when a left-button press will not get its release through `mouseEvent(.leftUp…)` — e.g.
    /// the press started a window drag: a pressed Button returns to its normal state (the next mouse move shows the
    /// hover state again).
    public func cancelMousePress() {
        assertOwned()
        beginWork()
        defer { endWork() }
        defer { mirror(.pressCancelled) }
        pressedMeter = nil
        for m in meters where m.handlesMouseItself {
            (m as? TextEditMeter)?.endSelection()
            m.mouseHover(inside: false, x: -1, y: -1)
            if closed { return }
        }
    }

    /// True when a click at the point would trigger (or be caught by) an action (used to decide click vs drag).
    public func hasAction(_ kind: MouseEventKind, x: Double, y: Double) -> Bool {
        assertOwned()
        return meter(at: x, y, handling: kind) != nil || rainmeterSection?.effectiveMouseAction(kind) != nil
    }

    /// Tracks MouseOverAction / MouseLeaveAction for meters and the skin.
    public func mouseMoved(x: Double, y: Double) {
        assertOwned()
        beginWork()
        defer { endWork() }
        defer { mirror(.moved(x: x, y: y)) }
        environmentValid = false
        if !mouseInside {
            mouseInside = true
            if let root = rainmeterSection, let a = root.effectiveMouseAction(.over), !a.isEmpty {
                withMouse(x: x, y: y, in: SkinRect(width: width, height: height)) { execute(a, from: root) }
            }
        }
        // Judgment: only the topmost self-handling meter whose own area (a Button's opaque pixels) is under the mouse
        // — the one a click presses — is hovered, so overlapping Buttons do not light up together.
        let hoveredSelfHandling = meters.last { $0.handlesMouseItself && $0.isHit(x: x, y: y, precise: true) }
        for m in meters where m.handlesMouseItself {
            m.mouseHover(inside: m === hoveredSelfHandling, x: x, y: y)
        }
        var now: Set<String> = []
        for m in meters where (m.effectiveMouseAction(.over) != nil || m.effectiveMouseAction(.leave) != nil)
            && m.isHit(x: x, y: y) {
            now.insert(m.name.lowercased())
        }
        // In the order of the meters, not of the sets (which Swift seeds at random in every process): when the pointer
        // enters or leaves two overlapping meters in one move, their actions run in the same order on every run.
        let entered = now.subtracting(hoveredMeters), left = hoveredMeters.subtracting(now)
        for key in inMeterOrder(entered) {
            if let m = meterIndex[key], let a = m.effectiveMouseAction(.over), !a.isEmpty {
                withMouse(x: x, y: y, in: m.frame) { execute(a, from: m) }
            }
        }
        for key in inMeterOrder(left) {
            if let m = meterIndex[key], let a = m.effectiveMouseAction(.leave), !a.isEmpty {
                withMouse(x: x, y: y, in: m.frame) { execute(a, from: m) }
            }
        }
        hoveredMeters = now
    }

    /// Mouse input for the measures that follow the mouse themselves (`Plugin=Mouse`, whose actions are "not limited
    /// to a meter"). The host reports every press, release, wheel notch and pointer movement its skin window gets,
    /// in skin coordinates — also the drags and the release of a press that started on the skin while the pointer is
    /// outside the window — *before* it hands the event to the meters (`mouseEvent`, `mouseMoved`). Presses that
    /// the manual's CTRL override takes out of the skin's hands (⌘ on the Mac) and Control-clicks (the Mac's right
    /// click, which opens the skin menu) are not reported.
    ///
    /// The skin keeps the buttons pressed on it: a drag counts only for those (a press that started elsewhere is not
    /// a drag of this skin), a release only for them, and a move without buttons first releases the buttons whose
    /// release never arrived (a menu or another window took it). It also turns the pointer crossing the skin's
    /// border into enter / leave. Nothing happens when the skin has no such measure.
    public func pointerEvent(_ event: PointerEvent, x: Double, y: Double) {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed, !pointerObservers.isEmpty else { return }
        defer { mirror(.pointer(event, x: x, y: y)) }
        environmentValid = false
        switch event {
        case .pressed(let button, let doubleClick):
            if !pointerInside {
                pointerInside = true
                notifyPointer(.enter, x: x, y: y)
                if closed { return }
            }
            pointerButtons.insert(button)
            notifyPointer(.down(button, doubleClick: doubleClick), x: x, y: y)
        case .released(let button):
            guard pointerButtons.remove(button) != nil else { return }
            notifyPointer(.up(button), x: x, y: y)
        case .moved:
            for button in MouseButton.allCases where pointerButtons.contains(button) {
                pointerButtons.remove(button)
                notifyPointer(.up(button), x: x, y: y)
                if closed { return }
            }
            pointerMoved(x: x, y: y)
        case .dragged:
            pointerMoved(x: x, y: y)
        case .scrolled(let kind):
            notifyPointer(.scroll(kind), x: x, y: y)
        case .exited:
            // During a press the drag positions tell where the pointer is.
            guard pointerButtons.isEmpty, pointerInside else { return }
            pointerInside = false
            notifyPointer(.leave, x: x, y: y)
        }
    }

    private func pointerMoved(x: Double, y: Double) {
        let inside = x >= 0 && y >= 0 && x < width && y < height
        if inside != pointerInside {
            pointerInside = inside
            notifyPointer(inside ? .enter : .leave, x: x, y: y)
            if closed { return }
        }
        notifyPointer(.move(dragging: MouseButton.allCases.filter { pointerButtons.contains($0) }), x: x, y: y)
    }

    private func notifyPointer(_ input: PointerInput, x: Double, y: Double) {
        for observer in pointerObservers {
            observer.pointerInput(input, x: x, y: y)
            if closed { return }
        }
    }

    /// Mouse input made outside the skin window — in other apps, on the desktop, in Deskset's other windows (another
    /// skin, the editor, the Manage window) — for the measures that follow the mouse anywhere on the screen
    /// (`Plugin=Slider`), in skin coordinates (so mostly outside 0…width × 0…height). The host reports only what
    /// `outsidePointerNeeds` asks for, and never an event its skin window got itself (that goes to `pointerEvent`).
    ///
    /// Like `pointerEvent`, the skin keeps the buttons pressed outside: a release counts only for those (a press made
    /// before the host watched, or on the skin, is not one), a drag drags only those, and a move without buttons first
    /// releases the ones whose release never arrived. A move without buttons over the skin is dropped while the skin
    /// window reports the pointer over itself (it last reported the pointer inside, `pointerEvent`, and still gets the
    /// mouse, `SkinHost.skinWindowTakesPointer`), so a move is not seen twice; over a hidden or click-through skin it
    /// counts. No wheel, no enter / leave, no double clicks: version 2 of the plugin has none.
    public func outsidePointerEvent(_ event: PointerEvent, x: Double, y: Double) {
        assertOwned()
        beginWork()
        defer { endWork() }
        guard !closed, !outsidePointerNeeds.isEmpty else { return }
        let needs = outsidePointerNeeds
        switch event {
        case .pressed(let button, _):
            guard needs.buttons.contains(button) else { return }
            environmentValid = false
            // A new press of a button still held here: its release never arrived.
            if outsideButtons.contains(button) {
                notifyOutside(.up(button), x: x, y: y)
                if closed { return }
            }
            outsideButtons.insert(button)
            notifyOutside(.down(button, doubleClick: false), x: x, y: y)
        case .released(let button):
            guard outsideButtons.remove(button) != nil else { return }
            environmentValid = false
            notifyOutside(.up(button), x: x, y: y)
        case .dragged:
            guard needs.wantsDrag(pressed: outsideButtons) else { return }
            environmentValid = false
            notifyOutside(.move(dragging: MouseButton.allCases.filter { outsideButtons.contains($0) }), x: x, y: y)
        case .moved:
            environmentValid = false
            for button in MouseButton.allCases where outsideButtons.contains(button) {
                outsideButtons.remove(button)
                notifyOutside(.up(button), x: x, y: y)
                if closed { return }
            }
            guard outsidePointerNeeds.moves else { return }
            // Over the skin, the skin window reports the move itself — unless it is hidden or lets the mouse through
            // now (`pointerInside` is what the window said last, and a hidden window says nothing more).
            let overSkin = pointerInside && x >= 0 && y >= 0 && x < width && y < height
            if overSkin && (host?.skinWindowTakesPointer(self) ?? false) { return }
            notifyOutside(.move(dragging: []), x: x, y: y)
        case .scrolled, .exited:
            return
        }
    }

    private func notifyOutside(_ input: PointerInput, x: Double, y: Double) {
        for observer in outsideObservers {
            observer.pointerInput(input, x: x, y: y)
            if closed { return }
        }
    }

    /// Recomputes `outsidePointerNeeds` (after every update, every top-level action and when the skin closes) and tells
    /// the host when it changed. Buttons nobody wants any more are forgotten, so a release the host no longer watches
    /// for is never reported late.
    private func refreshOutsidePointerNeeds() {
        guard !outsideObservers.isEmpty || !outsidePointerNeeds.isEmpty else { return }
        var needs = OutsidePointerNeeds()
        // Not before the load-time read of the options is done (a script's Initialize may run bangs during it).
        if !closed && optionsLoaded {
            for observer in outsideObservers { needs.formUnion(observer.outsidePointerNeeds()) }
        }
        outsideButtons.formIntersection(needs.buttons)
        guard needs != outsidePointerNeeds else { return }
        outsidePointerNeeds = needs
        host?.skinOutsidePointerNeedsChanged(self)
    }

    /// `keys` (lower-case meter names) in the order of the skin's meters; names of meters the skin no longer has last,
    /// sorted.
    private func inMeterOrder(_ keys: Set<String>) -> [String] {
        guard keys.count > 1 else { return Array(keys) }
        var ordered: [String] = []
        for m in meters {
            let key = m.name.lowercased()
            if keys.contains(key), !ordered.contains(key) { ordered.append(key) }
        }
        if ordered.count < keys.count { ordered += keys.subtracting(ordered).sorted() }
        return ordered
    }

    public func mouseExited() {
        assertOwned()
        beginWork()
        defer { endWork() }
        defer { mirror(.exited) }
        environmentValid = false
        for m in meters where m.handlesMouseItself { m.mouseHover(inside: false, x: -1, y: -1) }
        for key in inMeterOrder(hoveredMeters) {
            if let m = meterIndex[key], let a = m.effectiveMouseAction(.leave), !a.isEmpty { execute(a, from: m) }
        }
        hoveredMeters = []
        if mouseInside {
            mouseInside = false
            if let root = rainmeterSection, let a = root.effectiveMouseAction(.leave), !a.isEmpty {
                execute(a, from: root)
            }
        }
    }

    /// Tooltip for the topmost meter under the point.
    public func toolTip(at x: Double, _ y: Double) -> (title: String, text: String)? {
        toolTipInfo(at: x, y).map { ($0.title, $0.text) }
    }

    /// Tooltip (with icon, type and width) for the topmost meter under the point that has one; nil when the skin
    /// sets `ToolTipHidden=1` in `[Rainmeter]`.
    public func toolTipInfo(at x: Double, _ y: Double) -> ToolTipInfo? {
        assertOwned()
        guard !settings.toolTipHidden else { return nil }
        for m in meters.reversed() where m.isHit(x: x, y: y) {
            if let info = m.toolTipInfo { return info }
        }
        return nil
    }

    /// Cursor to show at the point: nil for the normal arrow, otherwise `MouseActionCursorName` or `"HAND"`.
    /// Manual (Mouse Actions → MouseActionCursor): a pointer is shown over a meter with a mouse action unless the
    /// topmost meter there sets `MouseActionCursor=0`. A disabled action is "detected, but cause[s] no change to the
    /// cursor" and blocks the meters behind it, like an empty action `[]`; a cleared action lets them through.
    /// Judgment: hover actions (MouseOver/MouseLeave) do not count.
    public func mouseCursorName(at x: Double, _ y: Double) -> String? {
        assertOwned()
        for m in meters.reversed() where m.isHit(x: x, y: y) {
            if !m.mouseActionCursor { return nil }
            switch Skin.cursorTarget({ SkinHitMap.Action(m.effectiveMouseAction($0)) }) {
            case .pointer: return m.mouseActionCursorName.isEmpty ? "HAND" : m.mouseActionCursorName
            case .blocked: return nil
            case .nothing: continue
            }
        }
        if let root = rainmeterSection, settings.mouseActionCursor,
           Skin.cursorTarget({ SkinHitMap.Action(root.effectiveMouseAction($0)) }) == .pointer {
            return settings.mouseActionCursorName.isEmpty ? "HAND" : settings.mouseActionCursorName
        }
        return nil
    }

    /// What a meter's (or the skin's) click actions do to the cursor (`mouseCursorName`).
    enum CursorTarget {
        /// An action runs: the pointer.
        case pointer
        /// Only caught actions (disabled, or `[]`): the arrow, and the meters behind do not count.
        case blocked
        /// No click action: the meters behind decide.
        case nothing
    }

    /// The cursor target of a section's click actions (hover actions do not count), given what each one does.
    static func cursorTarget(_ action: (MouseEventKind) -> SkinHitMap.Action) -> CursorTarget {
        var blocked = false
        for kind in MouseEventKind.allCases where kind != .over && kind != .leave {
            switch action(kind) {
            case .absent: continue
            case .caught: blocked = true
            case .runs: return .pointer
            }
        }
        return blocked ? .blocked : .nothing
    }

    /// `""` (a disabled action) or only brackets and blanks, like `[]` or `[ ][]`: detected but does nothing.
    static func isEmptyAction(_ action: String) -> Bool {
        action.utf8.allSatisfy { $0 == UInt8(ascii: "[") || $0 == UInt8(ascii: "]") || $0 == 0x20 || $0 == 0x09 }
    }

    // MARK: Logging & issues

    public func log(_ message: String, level: SkinLogLevel) {
        host?.skin(self, log: message, level: level)
    }

    /// Logs a message only the first time (for problems re-detected on every update, e.g. by dynamic sections).
    public func logOnce(_ message: String, level: SkinLogLevel) {
        // Messages may contain dynamic text (a MeasureName that changes on every update): keep the set bounded.
        guard loggedOnce.count < Skin.maxDistinctMessages else { return }
        if loggedOnce.insert(message).inserted { log(message, level: level) }
    }

    public func addIssue(_ issue: String) {
        guard issueSet.count < Skin.maxDistinctMessages else { return }
        if issueSet.insert(issue).inserted {
            issues.append(issue)
            noteSnapshotChange()
        }
    }

    /// Takes back a compatibility note that no longer applies — a transient one, such as a macOS permission the user
    /// granted after the note was added. Does nothing when the skin does not have that note; adding it again later
    /// works as for a new note.
    public func removeIssue(_ issue: String) {
        guard issueSet.remove(issue) != nil else { return }
        issues.removeAll { $0 == issue }
        noteSnapshotChange()
    }
}

extension Double {
    /// Clamps into `lo…hi` (NaN → `lo`), e.g. before converting to Int.
    func clamped(_ lo: Double, _ hi: Double) -> Double {
        isNaN ? lo : Swift.min(Swift.max(self, lo), hi)
    }
}

extension Skin {
    /// Registers the measure types that live outside Engine/ (Lua, bundled plugins) once per process.
    /// App-side plugins register themselves at app start.
    static func registerBuiltInExtensions() {
        _ = registerOnce
    }

    private static let registerOnce: Void = {
        LuaSupport.register()
        CorePlugins.register()
    }()
}

/// What `Skin.pointerEvent` passes on to the measures that follow the mouse themselves.
enum PointerInput: Equatable {
    case down(MouseButton, doubleClick: Bool)
    /// The release of a press made on the skin.
    case up(MouseButton)
    /// The pointer moved; `dragging`: the buttons pressed on the skin and still held, left to X2.
    case move(dragging: [MouseButton])
    case scroll(MouseEventKind)
    /// The pointer came over the skin / left it.
    case enter
    case leave
}

/// A measure that receives its skin's mouse input itself (`Plugin=Mouse`), in skin coordinates.
protocol SkinPointerObserver: AnyObject {
    func pointerInput(_ input: PointerInput, x: Double, y: Double)
}

/// A measure that also receives the mouse input made outside its skin window (`Plugin=Slider`), through the same
/// `pointerInput` (see `Skin.outsidePointerEvent`).
protocol SkinOutsidePointerObserver: SkinPointerObserver {
    /// What it wants from outside the skin window now: nothing while it is disabled, paused or closed, or has no
    /// action that such input could run.
    func outsidePointerNeeds() -> OutsidePointerNeeds
}

// MARK: - What a patch replaces (SkinPatch.swift)

extension Skin {
    /// Puts a patch's merged text in place of the loaded one (`patch(sources:)`): the document, its files, where each
    /// section and option was written, the section and style lookups built from it and `[Metadata]`. The caller has
    /// checked that the files and the sections are the same ones.
    func installPatchedSource(_ loaded: LoadedIniFile, mentionsAppearance: Bool) {
        document = loaded.document
        includedFiles = loaded.includedFiles
        sources = loaded.sources
        sectionIndex = [:]
        styleValueIndex = [:]
        for section in document.sections {
            let key = section.name.lowercased()
            if sectionIndex[key] == nil { sectionIndex[key] = section }
        }
        metadata = [:]
        for e in document.section(named: "Metadata")?.entries ?? [] { metadata[e.key] = e.value }
        if mentionsAppearance { usesMacAppearance = true }
    }

    /// The `[Variables]` definitions as last resolved, and the built-in values they were resolved with (the appearance
    /// variables as they are now).
    var variableDefinitions: (values: [String: String], builtins: [String: String]) {
        (definedVariables, definitionBuiltins.merging(currentEnvironment().appearance.variables) { _, new in new })
    }

    /// New definitions of the `[Variables]` in `changed` (nil: no longer defined). The new definition wins over a value
    /// set while the skin ran (`!SetVariable`), as after a reload — and as `seed(from:)` takes such a value only while its
    /// definition is the one it was set over. An editor preview goes on showing its value, and gives back the new
    /// definition when it ends.
    func redefineVariables(_ changed: [String: String?]) {
        for (key, value) in changed {
            definedVariables[key] = value
            if previewSavedVariables[key] != nil {
                previewSavedVariables[key] = .some(value)
            } else {
                variables[key] = value
            }
        }
    }

    /// Whether `close()` ran: the skin no longer updates.
    var isClosed: Bool { closed }

    /// Meter frames are computed again before the next read of a meter's position or size (a patch reads its sections
    /// in file order, and a later one may use an earlier one's new place).
    func markLayoutPending() { layoutPending = true }

    /// Lays the skin out after a patch and sizes the window again (the new text may make it larger or smaller, as a
    /// reload would) — once a preview showing now ends — then asks the host to draw.
    func finishPatch() {
        layout()
        if isPreviewing {
            sizeWaitsForPreviewEnd = true
        } else {
            updateSize(force: true)
        }
        needsDisplay()
    }

    /// When the last preview ends: the window takes the size a patch made while it showed.
    func sizeAfterPatchDuringPreview() {
        guard sizeWaitsForPreviewEnd else { return }
        sizeWaitsForPreviewEnd = false
        updateSize(force: true)
    }
}

// MARK: - What seeding reads and sets (Session/Seeding.swift)

extension Skin {
    /// Before the first update: the Calc `Counter` goes on from `counter` — its next update computes it again when the
    /// source keeps running beside this instance (`mirroring`, as `mirrorCounter(of:)`), else the one after it (as
    /// `continueCounter(from:)`).
    func seedCounter(_ counter: Int, mirroring: Bool) {
        counterBase = mirroring ? max(counter, 1) - 1 : counter
    }

    /// A variable set while another instance of the widget ran (`SkinRuntimeState`), as `!SetVariable` sets it.
    func seedVariable(_ key: String, _ value: String) {
        variables[key] = value
    }
}
