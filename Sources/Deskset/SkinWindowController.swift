import AppKit
import DesksetCore
import DesksetRender

/// The main-thread half of a running skin (docs/skin-threading.md §5.4): its window (`SkinPanel`, `SkinView`, the
/// glass), fades, hover polling, placement, dragging, snapping and keeping on screen, and the skin's `AppState`. The
/// other half, `SkinRuntime`, owns the `Skin`; this one reaches it only through the runtime: messages (`runtime.send`),
/// the skin's snapshot (`runtime.snapshot`), or exclusive access (`runtime.exclusive`) where it still reads the live
/// skin. It applies what the runtime asks of the main thread (`apply`), and tells the runtime what it did with the
/// window after every change (`publishFacts`): the runtime's window model (`SkinWindowModel`) follows it.
///
/// Its life: `AppController.activate` makes it and sends the runtime `.load`; the settings a first load seeds apply when
/// the runtime reports `.loaded`, the window is placed and shown when it reports `.started` (after the skin's first
/// update), and unloaded when it reports `.failed`. `stop` sends `.close`; the runtime
/// reports `.closed` when OnCloseAction has run. With the main executor all of it happens inside `activate` and `stop`.
/// The windows plugins show with it (FrostedGlass's backdrop, InputText's box) are its companions (`companions`).
final class SkinWindowController: NSObject, NSWindowDelegate, SkinRuntimeWindow, SkinCompanionHost {
    let config: String
    let file: String
    /// The skin's main file.
    var fileURL: URL { runtime.fileURL }
    /// The half that owns the skin.
    let runtime: SkinRuntime
    /// The live skin, for the self-tests, which own their skins on the main thread. App code goes through `runtime`.
    var skin: Skin! { runtime.skin }
    private(set) var window: SkinPanel
    /// The window's content view: the glass (`MacGlass`), then `view` in front of it.
    let contentView: SkinContentView
    let view: SkinView
    /// Where the skin's frames go: a layer of their own in `view`'s layer. Only the runtime's frame producer presents
    /// frames; the window tears it down once it has closed.
    let content: LayerContentProvider
    /// The glass behind the skin's drawing (`MacGlass`), in `contentView`.
    let glass = SkinGlassViews()
    /// FrostedGlass's backdrop and InputText's boxes, which the skin's plugins ask for.
    private(set) var companions: SkinWindowCompanions!
    private var hoverTimer: Timer?
    unowned let app: AppController
    /// The same app, held weakly: a window half that outlives its app (a self-test's, kept until its skin closed) must
    /// not reach it when AppKit calls its view afterwards (an appearance change reaches every window).
    private weak var owningApp: AppController?

    /// Hidden with !Hide / !HideFade (the skin keeps updating).
    private(set) var isHiddenByBang = false
    /// The mouse is over the skin window (tracked only when OnHover is set).
    private(set) var isHovering = false
    private(set) var isStopped = false
    /// A layout permanently retired this instance. Delayed host requests may arrive after its close callbacks.
    var retiredByLayout = false
    /// The skin is being closed (`stop`): OnCloseAction is running.
    private var isClosing = false
    /// The runtime reported `.loaded`: the window's settings apply.
    private(set) var isLoaded = false
    /// The runtime reported `.started`: the window is placed and shown (or kept hidden: StartHidden).
    private(set) var isStarted = false
    /// The runtime reported `.failed`: the skin could not be loaded, and the window was never shown.
    private(set) var loadFailed = false
    /// The runtime was sent `.load` (`load(_:fadeIn:)`).
    private var loadSent = false
    /// What waits for `.started` (`whenStarted`).
    private var startWaiters: [() -> Void] = []
    /// What waits for the start to be over, however it ends (`whenSettled`).
    private var settleWaiters: [() -> Void] = []
    /// The runtime reported `.closed`: OnCloseAction has run.
    private(set) var hasClosed = false
    /// Until the skin loaded, the window's facts wait (the first ones excepted): the runtime seeds its model with the
    /// first load's Default… settings, which `AppState` has only once the load is reported.
    private var holdsFacts = false
    /// How the window is shown once the skin started: fading in, and whether the windows are stacked again.
    private var startFade = false
    var restacksWhenStarted = true
    /// The reload the Studio asked for that made this window (`SkinReloadTicket`, from the load order): the Studio's
    /// editing session knows the copy as its own by it.
    private(set) var reloadTicket: SkinReloadTicket?
    /// Where the window goes once the skin started (top-left, as `moveTo` takes it): a step of the Studio that moves the
    /// widget with its files. Applied right after the window is placed, before it is shown.
    var moveWhenStarted: WidgetPosition?
    /// The window of the copy this one replaces, kept on screen with its last frame (`stop(keepsWindow:)`) until this
    /// one has started, failed or been stopped (`settled`): a reload on another thread does not make the widget vanish
    /// meanwhile.
    var replacedWindow: SkinWindowController?
    /// The window was stopped but kept (`stop(keepsWindow:)`) until the copy replacing it settles.
    private(set) var isKeptForReplacement = false
    /// The skin's updates are paused (as the runtime's: `pauseUpdates` / `resumeUpdates`): no hover tracking meanwhile.
    private var updatesPaused = false
    /// Updates stopped by `pauseUpdates()` (sleep, locked screens) until `resumeUpdates`.
    var areUpdatesPaused: Bool { updatesPaused }
    /// Lua `SKIN:FadeWindow`: the alpha (0…255) the window was faded to, and the saved AlphaValue it stands in for.
    /// It is not saved: a refresh, or any change of the saved AlphaValue (!SetTransparency, the menu, the Manage
    /// window), ends it.
    struct ActiveFade: Equatable {
        var start: CGFloat
        var target: CGFloat
        var startTime: TimeInterval
        var duration: TimeInterval
    }

    private(set) var fadedAlpha: (value: Int, base: Int)?
    private(set) var fadeGeneration = 0
    private(set) var activeFade: ActiveFade?
    /// Monotonic clock used to interpolate in-flight fade interruptions (injected in self-tests).
    var fadeNow: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }

    /// The last of the skin's own window changes applied here (`SkinWindowFacts.modelSequence`).
    private var appliedModelSequence = 0
    /// Counts the facts published, and the ones sent last.
    private var factsSequence = 0
    private var sentFacts: SkinWindowFacts?
    /// A press on the skin that may drag its window is under way (`SkinView`): the skin's moves wait for its release.
    private(set) var isDragPressActive = false
    /// The skin's latest move while a press may drag the window: applied at the release, unless the press became a
    /// drag (a drag in progress wins).
    private(set) var heldMove: SkinWindowChange?

    /// Largest window side in points: guards against skins whose size formulas explode.
    static let maxWindowSide: CGFloat = SkinRuntime.maxWindowSide
    /// Most bangs one skin passes on to another inside a single chain.
    static let maxForwardDepth = SkinRuntime.maxHops

    var state: SkinState { app.state.skin(config) ?? SkinState(file: file) }
    var isSelected: Bool { app.skinSelection.contains(config) }
    /// ClickThrough as it applies now (a selected skin takes the mouse).
    var isClickThrough: Bool { windowSettings.effectiveClickThrough }
    /// ⌘ or Control is held over this click-through skin, so it takes the mouse for now (`ClickThroughOverride`).
    private(set) var clickThroughOverridden = false
    /// Click-through and not overridden: the mouse passes through.
    var passesMouseThrough: Bool { isClickThrough && !clickThroughOverridden }

    func setClickThroughOverridden(_ overridden: Bool) {
        guard overridden != clickThroughOverridden, !isStopped else { return }
        clickThroughOverridden = overridden
        applyMouseHandling()
    }
    var zoomOverridePercent: Int? { state.zoomOverridePercent }
    var isZoomForced: Bool { app.state.forceDefaultZoom }
    var effectiveZoomFactor: Double {
        Double(isZoomForced ? app.state.defaultZoomPercent : zoomOverridePercent ?? app.state.defaultZoomPercent) / 100
    }
    /// The zoom already applied to the window's frame, independent of pending settings messages.
    private(set) var windowZoomFactor: Double = 1
    /// A selection drag supplies its desired top-left point in AppKit screen coordinates.
    var zoomPositionOverride: NSPoint?
    private var selectedFlagOverrides: [SkinWindowFlag: Bool] = [:]

    private var windowSettings: SkinWindowSettings {
        SkinWindowSettings(state, hidden: isHiddenByBang,
                           fadedAlpha: fadedAlpha.map { SkinFadedAlpha(value: $0.value, base: $0.base) },
                           defaultZoomPercent: app.state.defaultZoomPercent, forceDefaultZoom: isZoomForced,
                           isSelected: isSelected, selectedFlagOverrides: selectedFlagOverrides)
    }

    func requestZoom(percent: Int?, completion: (() -> Void)? = nil) {
        guard !isStopped else { completion?(); return }
        runtime.send(.setZoom(percent: percent, completion: { [weak self] in
            // A selected peer at the zoom limit still follows the gesture's shared translation.
            if let self, !self.isStopped, let point = self.zoomPositionOverride,
               self.window.frame.minX != point.x || self.window.frame.maxY != point.y {
                self.resize(to: self.window.frame.size, zoomFactor: self.windowZoomFactor)
            }
            completion?()
        }))
    }

    func refreshZoomSettings() {
        guard !isStopped else { return }
        publishFacts(force: true)
    }

    func selectionDidChange() {
        if !isSelected { selectedFlagOverrides.removeAll() }
        applyWindowSettings()
        view.updateSelectionOverlay()
    }

    /// The skin defines OnFocusAction or OnUnfocusAction, or has a TextEditMeter (from the snapshot).
    var wantsFocus: Bool {
        SnapshotAudit.check("wantsFocus", runtime, snapshot: runtime.snapshot.wantsFocus,
                            live: {
                                !$0.settings.onFocusAction.isEmpty || !$0.settings.onUnfocusAction.isEmpty
                                    || $0.meters.contains { $0 is TextEditMeter }
                            })
    }

    /// Whether the skin can currently be seen (loaded, not hidden by a bang).
    var isShown: Bool { !isStopped && !isHiddenByBang && window.isVisible }

    /// A window for `file` of `config` whose skin runs on `executor` (the main executor, unless a self-test puts it on
    /// a thread of its own) and loads when it is sent `.load` (`load(_:fadeIn:)`).
    init(config: String, file: String, app: AppController, executor: SkinExecutor) {
        self.config = config
        self.file = file
        self.app = app
        owningApp = app
        view = SkinView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
        contentView = SkinContentView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
        contentView.addSubview(view)
        content = LayerContentProvider(in: view)
        window = SkinWindowController.makePanel()
        runtime = SkinRuntime(config: config, file: file, skinsDirectory: app.skinsDirectory, executor: executor,
                              content: content, defersPeerBangs: app.threading == .pool, watchdog: app.workWatchdog,
                              system: app.system)
        super.init()
        companions = SkinWindowCompanions(host: self, runtime: runtime)
        runtime.window = self
        runtime.directoryStore = app.skinDirectory
        // The window model starts from the window as it is: loading may read #CURRENTCONFIGX# already.
        publishFacts()
        holdsFacts = true
        window.contentView = contentView
    }

    /// Self-tests: a window whose skin loads at once, on the main executor, and is not started (`start(fadeIn:)`
    /// starts it). Throws when the skin cannot be loaded.
    convenience init(config: String, file: String, app: AppController) throws {
        self.init(config: config, file: file, app: app, executor: MainSkinExecutor.shared)
        holdsFacts = false
        let loaded = try runtime.load(configState: app.state.skin(config))
        wireUp()
        if loaded.registeredFonts { app.fontsChanged(except: self) }
        for issue in loaded.issues { Log.write(issue, level: .warning, source: config) }
    }

    /// The window takes AppKit's calls once the skin loaded (NSWindow does not retain its delegate).
    private func wireUp() {
        window.delegate = self
        view.controller = self
    }

    static func makePanel() -> SkinPanel {
        let panel = SkinPanel(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.acceptsMouseMovedEvents = true
        // AppKit shows a window's tooltips only while its app is active, and Deskset (a menu bar app whose panels
        // never activate it) almost never is: skin tooltips (ToolTipText) show whichever app is in front.
        panel.allowsToolTipsWhenApplicationIsInactive = true
        panel.animationBehavior = .none
        panel.isExcludedFromWindowsMenu = true
        panel.tabbingMode = .disallowed
        // ⌘H (hiding the app from the Manage window) must not hide the widgets.
        panel.canHide = false
        panel.level = WindowGeometry.level(forAlwaysOnTop: -2)
        panel.collectionBehavior = WindowGeometry.collectionBehavior(forAlwaysOnTop: -2)
        // `ignoresMouseEvents` is deliberately left at its default: then clicks on fully transparent pixels pass
        // through to what is below, like Rainmeter (skins use `SolidColor=0,0,0,1` to make an area clickable).
        return panel
    }

    // MARK: Lifecycle

    /// Sends the runtime `.load`: it loads and starts the skin and reports `.loaded` and `.started` (then the window is
    /// placed and shown, fading in over FadeDuration when `fadeIn`) or `.failed`. With the main executor all of it
    /// happens before this returns.
    func load(_ order: SkinLoadOrder, fadeIn: Bool) {
        loadSent = true
        startFade = fadeIn
        updatesPaused = order.paused
        reloadTicket = order.ticket
        runtime.send(.load(order))
    }

    /// `.loaded`: the skin loaded (its first update comes next). Its fonts and notes reach the app, a first load's
    /// Default… settings are saved, and StartHidden and the window settings apply, as before the first update.
    private func loaded(_ report: SkinLoadReport) {
        guard !isStopped, !isLoaded else { return }
        isLoaded = true
        holdsFacts = false
        wireUp()
        // Skins measured before these fonts existed drew their text with a fallback font. (Fonts also announces the
        // change, later; `fontsChanged` does not pass the same fonts on twice.)
        if report.registeredFonts { app.fontsChanged(except: self) }
        for issue in report.issues { Log.write(issue, level: .warning, source: config) }
        seed(report.windowDefaults)
        prepareToShow()
    }

    /// `.started`: the skin made its first update. The window is placed and shown; then the app hears of it, and the
    /// Studio of its reload (after the Studio followed the new copy: `AppController.skinStarted`).
    private func started(_ report: SkinStartReport) {
        guard !isStopped, isLoaded, !isStarted else { return }
        isStarted = true
        show(fadeIn: startFade, size: report.size)
        focusTextEditIfNeeded()
        app.skinStarted(self)
        if let ticket = report.ticket { app.studioReload(ticket, .started, self) }
        let waiters = startWaiters
        startWaiters = []
        for body in waiters { body() }
        settled()
    }

    /// The runtime was sent `.load` and has reported neither `.started` nor `.failed` yet, and the window was not stopped
    /// meanwhile: a skin on a thread of its own is loading (with the main executor, never once `activate` returned).
    var isStarting: Bool { loadSent && !isStarted && !loadFailed && !isStopped }

    /// Runs `body` on the main thread once the skin has started and its window is placed (`.started`); at once when it
    /// is not starting (`isStarting`). A `body` still waiting is dropped when the skin never starts (the load failed, or
    /// the window was stopped first). What uses the window right after `activate` waits with it (the Studio opening on
    /// a skin it just loaded).
    func whenStarted(_ body: @escaping () -> Void) {
        guard isStarting else { return body() }
        startWaiters.append(body)
    }

    /// Runs `body` on the main thread once the skin is no longer starting (`isStarting`): it started, its load failed,
    /// or the window was stopped first; at once when it is not starting. Loading skins one after another waits with it
    /// (`AppController.activateInOrder`).
    func whenSettled(_ body: @escaping () -> Void) {
        guard isStarting else { return body() }
        settleWaiters.append(body)
    }

    private func settled() {
        if let old = replacedWindow {
            replacedWindow = nil
            old.closeReplacedWindow(by: self)
        }
        let waiters = settleWaiters
        settleWaiters = []
        for body in waiters { body() }
    }

    /// The window kept for this copy, which has not started: it is handed on to the copy replacing this one.
    func takeReplacedWindow() -> SkinWindowController? {
        defer { replacedWindow = nil }
        return replacedWindow
    }

    /// The copy replacing this one settled (`replacedWindow`): the new window, when it shows, goes where this one was in
    /// the stacking, and this one closes.
    func closeReplacedWindow(by new: SkinWindowController) {
        guard isKeptForReplacement else { return }
        isKeptForReplacement = false
        if app.presentsWindows && window.isVisible && new.window.isVisible {
            new.window.order(.above, relativeTo: window.windowNumber)
        }
        window.orderOut(nil)
        window.close()
        companions.tearDown()
        content.teardown()
    }

    /// `.failed`: the skin could not be loaded. The window, never shown, goes; the app unloads the config, and the
    /// Studio hears of its reload.
    private func failed(_ error: String, ticket: SkinReloadTicket?) {
        guard !loadFailed, !isLoaded else { return }
        loadFailed = true
        startWaiters = []
        holdsFacts = false
        isStopped = true
        hasClosed = true
        window.delegate = nil
        window.close()
        companions.tearDown()
        content.teardown()
        app.skinFailed(self, error: error)
        if let ticket { app.studioReload(ticket, .failed, self) }
        settled()
    }

    /// Self-tests: starts a window whose skin loaded at once (`init(config:file:app:)`): the first update, placement,
    /// then the window is shown (fading in over FadeDuration when `fadeIn`). With StartHidden it stays hidden until
    /// !Show.
    func start(fadeIn: Bool) {
        guard !isStarted, !isStopped else { return }
        isLoaded = true
        isStarted = true
        prepareToShow()
        runtime.prepareInitialPlacement(placementContext)
        // The first update, then the update clock (which never fires inline).
        runtime.send(.start)
        show(fadeIn: fadeIn, size: runtime.snapshot.size)
    }

    /// Before the skin's first update: StartHidden, and the window settings (published: the model has the settings a
    /// first load seeded, which the runtime gave it already).
    private func prepareToShow() {
        if state.startHidden { isHiddenByBang = true }
        applyWindowSettings()
    }

    /// How many times the window was placed and shown at a start (ordered in when the app presents windows and the skin
    /// does not start hidden). Self-tests.
    private(set) var showCount = 0
    private var hasPlacedWindow = false
    private var hasStoredInitialPosition = false

    /// Places the window for a skin of `size` (then where a step of the Studio moves it: `moveWhenStarted`) and shows
    /// it with its first frame (fading in when `fadeIn`), unless it starts hidden.
    private func show(fadeIn: Bool, size: CGSize) {
        showCount += 1
        placeWindow(size: size)
        if let place = moveWhenStarted {
            moveWhenStarted = nil
            moveTo(x: place.x, y: place.y)
        }
        if app.presentsWindows && !isHiddenByBang {
            let target = targetAlpha
            let duration = fadeIn ? SkinVisibility.fadeSeconds(state.fadeDuration) : 0
            orderIn(alpha: duration > 0 ? 0 : target)
            if duration > 0 { animateAlpha(to: target, duration: duration) }
        }
        publishFacts()
    }

    /// `.closed`: OnCloseAction has run. The Studio hears of it when the close was part of a reload it asked for.
    private func closed(ticket: SkinReloadTicket?) {
        hasClosed = true
        if let ticket { app.studioReload(ticket, .closed, self) }
    }

    /// Self-tests: told right before the window is ordered in (`orderIn`).
    var willOrderIn: (() -> Void)?

    /// Orders the window in at `alpha`, with its first frame drawn already: a skin's window never shows before its
    /// skin has drawn (a skin that started hidden draws its first frame here). The headless self-tests call it to see
    /// what the window would show: without presented windows nothing is ordered in.
    func orderIn(alpha: CGFloat) {
        activeFade = nil
        runtime.send(.firstFrame)
        willOrderIn?()
        guard app.presentsWindows else { return }
        window.alphaValue = alpha
        window.orderFrontRegardless()
    }

    /// Stops updating, runs OnCloseAction (the runtime reports `.closed` when it has: `runtime.whenClosed`) and
    /// closes the window (fading out when `fadeOut`), with its companions. `ticket`: the reload the Studio asked for
    /// that this close is part of (the Studio hears of the close, then of `.closed`).
    ///
    /// `keepsWindow`: the copy replacing this one loads on another thread; the window stays as it is, showing its last
    /// frame, until that copy settles (`closeReplacedWindow`). Its InputText boxes close now.
    func stop(fadeOut: Bool = false, ticket: SkinReloadTicket? = nil, keepsWindow: Bool = false) {
        guard !isStopped, !isClosing else { return }
        app.mouseCapture.clear(for: self)
        app.skinSelection.remove(self)
        app.skinToolTips.hide(for: view)
        startWaiters = []
        hoverTimer?.invalidate()
        hoverTimer = nil
        // A copy a reload of the Studio's made, stopped before it started, will never report its start.
        if let own = reloadTicket, !isStarted, !loadFailed { app.studioReload(own, .abandoned, self) }
        if let ticket { app.studioReload(ticket, .closing, self) }
        // OnCloseAction runs while the skin can still handle bangs (it cannot reload or unload itself any more).
        isClosing = true
        runtime.send(.close(fadeOut: fadeOut, ticket: ticket))
        // This window half stays until the skin has closed (at once on the main executor): OnCloseAction's requests
        // (config, menu and system bangs, what it opens, bangs for configs that are loading) and the Studio's
        // `.closed(ticket)` come through it.
        runtime.whenClosed { withExtendedLifetime(self) {} }
        isStopped = true
        endDragPress(moved: false)
        holdsFacts = false
        publishFacts()
        let window = self.window
        window.delegate = nil
        fadeGeneration += 1
        let start = activeFade != nil ? currentFadeAlpha() : nil
        activeFade = nil
        let duration = fadeOut && window.isVisible && app.presentsWindows
            ? SkinVisibility.fadeSeconds(state.fadeDuration) : 0
        let content = self.content, companions = self.companions!
        defer { settled() }
        if keepsWindow {
            isKeptForReplacement = true
            companions.closePrompts()
            return
        }
        guard duration > 0 else {
            window.orderOut(nil)
            window.close()
            companions.tearDown()
            content.teardown()
            return
        }
        if let start { window.alphaValue = start }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            window.animator().alphaValue = 0
            companions.animateAlpha(to: 0)
        }, completionHandler: {
            // Keeps the controller (and so the skin's last frame) alive until the fade has finished.
            withExtendedLifetime(self) {
                window.orderOut(nil)
                window.close()
                companions.tearDown()
                content.teardown()
            }
        })
    }

    // MARK: Updates

    /// `Update` in ms → timer interval (`SkinRuntime.updateInterval`).
    static func updateInterval(_ milliseconds: Int) -> TimeInterval? { SkinRuntime.updateInterval(milliseconds) }

    /// The update clock's slack (`SkinRuntime.timerTolerance`).
    static func timerTolerance(_ interval: TimeInterval) -> TimeInterval { SkinRuntime.timerTolerance(interval) }

    /// Sleep / screens asleep / session switched away: no updates and no drawing.
    func pauseUpdates() {
        guard !updatesPaused else { return }
        updatesPaused = true
        runtime.send(.pause)
        updateHoverTracking()
    }

    /// `updateNow`: catch up at once (not for `Update=-1` skins: see `SkinRuntime`).
    func resumeUpdates(updateNow: Bool) {
        guard updatesPaused, !isStopped else { return }
        updatesPaused = false
        runtime.send(.resume(updateNow: updateNow))
        updateHoverTracking()
    }

    /// The Mac woke from sleep: the skin runs OnWakeAction and updates, and its clock starts again when it was paused.
    func systemDidWake() {
        guard !isStopped else { return }
        runtime.send(.wake)
        guard !isStopped, updatesPaused else { return }
        updatesPaused = false
        updateHoverTracking()
    }

    // MARK: Window settings

    func applyWindowSettings(animated: Bool = false) {
        guard !isStopped else { return }
        let s = state
        window.level = WindowGeometry.level(forAlwaysOnTop: s.alwaysOnTop)
        window.collectionBehavior = WindowGeometry.collectionBehavior(forAlwaysOnTop: s.alwaysOnTop)
        updateHoverTracking()
        applyMouseHandling()
        applyAlpha(animated: animated)
        // A pending !HideFade may have been cut short by the new alpha: make sure a hidden skin is really gone.
        if isHiddenByBang && window.isVisible { window.orderOut(nil) }
        if isHiddenByBang { app.skinToolTips.hide(for: view) }
        // ClickThrough has no tooltips.
        view.updateToolTips()
        publishFacts()
    }

    private var targetAlpha: CGFloat {
        let s = state
        return SkinVisibility.targetAlpha(alphaValue: effectiveAlphaValue, onHover: isSelected ? 0 : s.onHover, hovering: isHovering,
                                          hidden: isHiddenByBang)
    }

    /// The saved AlphaValue, or the value a Lua FadeWindow faded to while that AlphaValue is unchanged.
    var effectiveAlphaValue: Int {
        let saved = state.alphaValue
        if let faded = fadedAlpha, faded.base == saved { return faded.value }
        return saved
    }

    /// Ends a Lua FadeWindow override (the saved AlphaValue was set again, even to the same value).
    func clearFadedAlpha() {
        fadedAlpha = nil
        publishFacts()
    }

    /// Lua `SKIN:FadeWindow(from, to)`: the window goes to `from` and fades to `to` (0…255) over FadeDuration. The
    /// saved AlphaValue does not change (see `fadedAlpha`); OnHover and !Hide / !Show work on top of the new value.
    func fadeWindow(from: Int, to: Int) {
        guard !isStopped else { return }
        let from = min(max(from, 0), 255), to = min(max(to, 0), 255)
        fadedAlpha = (to, state.alphaValue)
        defer { publishFacts() }
        guard !isHiddenByBang else { return }
        activeFade = nil
        let duration = SkinVisibility.fadeSeconds(state.fadeDuration)
        if duration > 0 && app.presentsWindows && window.isVisible { window.alphaValue = CGFloat(from) / 255 }
        animateAlpha(to: targetAlpha, duration: duration)
    }

    /// ClickThrough ("all mouse over detection is disabled, and mouse clicks will pass through the skin") and
    /// OnHover=Hide while hovered.
    private func applyMouseHandling() {
        let s = state
        if isClickThrough { app.clickThroughOverride.watch() } else { clickThroughOverridden = false }
        let ignore = passesMouseThrough
            || (!isSelected && isHovering && SkinVisibility.passesClicksWhileHovering(onHover: s.onHover))
        if ignore {
            if !window.ignoresMouseEvents { window.ignoresMouseEvents = true }
        } else if window.ignoresMouseEvents {
            // Setting `ignoresMouseEvents = false` would make even fully transparent pixels catch clicks; a fresh
            // panel gets the default per-pixel behaviour back.
            replacePanel()
        }
        if ignore {
            runtime.send(.pointer(.exited, x: -1, y: -1))
            runtime.send(.exited)
        }
    }

    private func replacePanel() {
        let old = window
        let panel = SkinWindowController.makePanel()
        panel.setFrame(old.frame, display: false)
        panel.level = old.level
        panel.collectionBehavior = old.collectionBehavior
        panel.alphaValue = old.alphaValue
        old.delegate = nil
        // The skin's drawing and its glass move to the new panel together.
        panel.contentView = contentView
        panel.delegate = self
        window = panel
        if old.isVisible && app.presentsWindows {
            panel.order(.above, relativeTo: old.windowNumber)
            if !panel.isVisible { panel.orderFrontRegardless() }
        }
        old.orderOut(nil)
        old.close()
        runtime.send(.frameWanted)
    }

    func currentFadeAlpha() -> CGFloat {
        guard let active = activeFade, active.duration > 0 else { return window.alphaValue }
        let t = min(max((fadeNow() - active.startTime) / active.duration, 0), 1)
        let eased = t * t * (3 - 2 * t)
        return active.start + (active.target - active.start) * CGFloat(eased)
    }

    private func applyAlpha(animated: Bool) {
        let target = targetAlpha
        if !animated, let active = activeFade, abs(active.target - target) < 1e-6 {
            // Unrelated window setting changes must not snap an in-flight fade with the same target.
            return
        }
        animateAlpha(to: target, duration: animated ? SkinVisibility.fadeSeconds(state.fadeDuration) : 0)
    }

    private func animateAlpha(to target: CGFloat, duration: TimeInterval, completion: (() -> Void)? = nil) {
        fadeGeneration += 1
        let generation = fadeGeneration
        guard duration > 0, app.presentsWindows else {
            activeFade = nil
            window.alphaValue = target
            companions.windowChanged()
            completion?()
            return
        }
        let start = currentFadeAlpha()
        if activeFade != nil {
            // Reset model alpha to the current visual alpha before redirecting NSAnimationContext.
            window.alphaValue = start
        }
        let fade = ActiveFade(start: start, target: target, startTime: fadeNow(), duration: duration)
        activeFade = fade
        let window = self.window, companions = self.companions!
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            window.animator().alphaValue = target
            companions.animateAlpha(to: target)
        }, completionHandler: { [weak self] in
            guard let self, generation == self.fadeGeneration else { return }
            self.activeFade = nil
            completion?()
        })
    }

    /// Headless self-test helper to exercise active fade tracking and interruption without an AppKit window loop.
    func seedActiveFadeForTesting(start: CGFloat, target: CGFloat, startTime: TimeInterval, duration: TimeInterval) {
        fadeGeneration += 1
        activeFade = ActiveFade(start: start, target: target, startTime: startTime, duration: duration)
        window.alphaValue = target
    }

    /// Whether a click brings the skin in front of the windows at its level. AlwaysOnTop manual: "Normal. … will be
    /// brought to the foreground"; a clicked Topmost skin likewise comes in front of other topmost windows (a
    /// non-activating panel is not raised by AppKit on its own). Bottom and On Desktop skins "stay behind other
    /// normal application windows" in load order; Stay Topmost has its own level.
    static func bringsToFrontOnClick(alwaysOnTop: Int) -> Bool { alwaysOnTop == 0 || alwaysOnTop == 1 }

    func bringToFrontOnClick() {
        guard app.presentsWindows, !isStopped, !isHiddenByBang, window.isVisible,
              SkinWindowController.bringsToFrontOnClick(alwaysOnTop: state.alwaysOnTop) else { return }
        window.orderFrontRegardless()
    }

    /// !Show / !Hide (`fade`: !ShowFade / !HideFade, over FadeDuration).
    func setHidden(_ hidden: Bool, fade: Bool) {
        guard !isStopped else { return }
        isHiddenByBang = hidden
        defer { publishFacts() }
        updateHoverTracking()
        let duration = fade ? SkinVisibility.fadeSeconds(state.fadeDuration) : 0
        if hidden {
            animateAlpha(to: 0, duration: window.isVisible ? duration : 0) { [weak self] in
                guard let self, self.isHiddenByBang else { return }
                self.window.orderOut(nil)
                self.publishFacts()
            }
        } else {
            if !window.isVisible && app.presentsWindows {
                // A skin that started hidden shows its first frame; the others one frame, when they redrew meanwhile
                // (the window's facts tell the runtime it can be seen again).
                orderIn(alpha: duration > 0 ? 0 : targetAlpha)
            }
            applyMouseHandling()
            animateAlpha(to: targetAlpha, duration: duration)
        }
    }

    // MARK: OnHover

    private func updateHoverTracking() {
        let wanted = !isSelected && state.onHover != 0 && isLoaded && !isHiddenByBang && !isStopped && !updatesPaused
        if wanted {
            guard hoverTimer == nil else { return }
            // The window may ignore the mouse (ClickThrough, or hidden by OnHover=Hide), so hover is detected by
            // polling the pointer position rather than with tracking areas.
            let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.pollHover() }
            t.tolerance = 0.05
            RunLoop.main.add(t, forMode: .common)
            hoverTimer = t
        } else {
            hoverTimer?.invalidate()
            hoverTimer = nil
            isHovering = false
        }
    }

    private func pollHover() {
        let inside = window.isVisible && window.frame.contains(NSEvent.mouseLocation)
        guard inside != isHovering else { return }
        isHovering = inside
        applyMouseHandling()
        applyAlpha(animated: true)
        publishFacts()
    }

    // MARK: Placement

    private var screens: [WindowGeometry.Screen] { EnvironmentStore.shared.currentScreens }
    private var primaryHeight: CGFloat { WindowGeometry.primaryHeight(screens) }

    /// The window size for the skin's size (from the snapshot).
    private var skinSize: NSSize { runtime.snapshot.size }

    /// KeepOnScreen, or at least not lost entirely off-screen.
    private func constrained(_ frame: CGRect) -> CGRect {
        let screens = self.screens
        if windowSettings.effectiveKeepOnScreen { return WindowGeometry.keptOnScreen(frame, screens: screens) }
        return isSelected ? frame : WindowGeometry.rescuedIfOffScreen(frame, screens: screens)
    }

    func keptOnScreen(_ frame: CGRect) -> CGRect { WindowGeometry.keptOnScreen(frame, screens: screens) }

    /// `DefaultWindowX` / `DefaultWindowY` / `DefaultAnchorX` / `DefaultAnchorY` of a config loaded for the first
    /// time (see `seed(_:)`), used by the first placement.
    private var defaultPosition: (x: String, y: String, anchorX: String, anchorY: String)?

    /// Captured on the main thread; resolving later never needs to consult AppKit or the app from a skin executor.
    var placementContext: SkinPlacementContext {
        let session = app.sessionPositions[config.lowercased()].map { NSPoint(x: $0.0, y: $0.1) }
        return SkinPlacementContext(state: state, sessionPosition: session, cascadeIndex: app.controllers.count,
            cascadeVisibleFrame: NSScreen.main?.visibleFrame ?? screens.first?.visibleFrame
                ?? CGRect(x: 0, y: 0, width: 1440, height: 900), defaultPosition: defaultPosition)
    }

    /// First load of a config (no saved settings): the skin's `Default…` options in `[Rainmeter]` (`defaults`, which
    /// its runtime read and seeded its window model with) become its window settings (manual: skin sections of
    /// Rainmeter.ini, and "Default" values a skin may set for them).
    private func seed(_ defaults: [String: String]) {
        guard !defaults.isEmpty else { return }
        app.state.update(config) { $0 = $0.seeded(with: defaults) }
        func value(_ key: String) -> String? { defaults[key].flatMap { $0.isEmpty ? nil : $0 } }
        if value("WindowX") != nil || value("WindowY") != nil {
            defaultPosition = (value("WindowX") ?? "0", value("WindowY") ?? "0", value("AnchorX") ?? "0",
                               value("AnchorY") ?? "0")
        }
    }

    /// `state` with the values of `defaults` (keys as in `SkinSettings.windowDefaults`) that can be read; the
    /// others keep their current value (`SkinState.seeded(with:)`).
    static func seededState(_ state: SkinState, defaults: [String: String]) -> SkinState {
        state.seeded(with: defaults)
    }

    /// Positions the window from saved state (top-left coordinates), the position it had earlier in this session
    /// (SavePosition=0), the skin's DefaultWindowX / DefaultWindowY on its first load, or cascades a new skin. `size`:
    /// the skin's (its snapshot's when nil).
    func placeWindow(size: CGSize? = nil) {
        let size = size ?? skinSize
        let s = state
        let placement = placementContext.resolve(settings: windowSettings, size: size, screens: screens,
                                                 zoomFactor: effectiveZoomFactor)
        let frame = placement.frame
        if let p = placement.resolvedLayoutPosition, s.x == nil || s.y == nil {
            app.state.update(config) { $0.x = Double(p.x); $0.y = Double(p.y) }
        }
        windowZoomFactor = effectiveZoomFactor
        window.setFrame(frame, display: false)
        view.frame = NSRect(origin: .zero, size: size)
        defaultPosition = nil
        hasPlacedWindow = true
        if placement.isNew {
            saveFrame(frame, force: true)
            hasStoredInitialPosition = true
        }
        publishFacts()
    }

    /// Displays were added, removed or rearranged: re-derive the position from the saved or session one (so a skin
    /// returns to a monitor that comes back and re-evaluates relative coordinates even with SavePosition=0) and keep
    /// it on screen, without saving the adjusted position.
    func screensChanged() {
        guard !isStopped else { return }
        if isStarted {
            let hasPosition = state.windowX != nil || state.windowY != nil
                || (state.x != nil && state.y != nil)
                || app.sessionPositions[config.lowercased()] != nil
            if hasPosition {
                placeWindow()
            } else {
                window.setFrame(constrained(window.frame), display: false)
            }
            publishFacts()
        }
        runtime.send(.displayMetricsChanged)
    }

    /// After a drag or !Move.
    func windowMoved(preservingPositionExpressions: Bool = false) {
        var frame = window.frame
        if windowSettings.effectiveKeepOnScreen {
            frame = keptOnScreen(frame)
            window.setFrameOrigin(frame.origin)
        }
        saveFrame(frame, preservingPositionExpressions: preservingPositionExpressions)
        publishFacts()
    }

    private func saveFrame(_ frame: CGRect, force: Bool = false, preservingPositionExpressions: Bool = false) {
        let p = WindowGeometry.topLeft(of: frame, primaryHeight: primaryHeight)
        let key = config.lowercased()
        // SavePosition: "changes to the window position will be saved". A new skin's first position is always
        // stored so it does not cascade somewhere else next time. Only unsaved session-only moves stay in
        // sessionPositions, so SavePosition=0 skins without a session move still resolve saved WindowX/WindowY.
        if !state.savePosition && !force {
            app.sessionPositions[key] = (p.x, p.y)
            return
        }
        app.sessionPositions.removeValue(forKey: key)
        let position = WindowPosition.moved(x: p.x, y: p.y, windowX: state.windowX, windowY: state.windowY,
                                            anchorX: state.anchorX, anchorY: state.anchorY, skinSize: frame.size,
                                            screens: screens, autoSelectScreen: state.autoSelectScreen,
                                            zoomFactor: windowZoomFactor)
        app.state.update(config) {
            $0.file = file
            $0.x = p.x
            $0.y = p.y
            if !preservingPositionExpressions {
                $0.windowX = position.x
                $0.windowY = position.y
            }
        }
    }

    /// Snaps to screen edges and nearby skins (SnapEdges).
    func snapped(_ frame: NSRect) -> NSRect {
        let others = app.controllers.values.filter { $0 !== self && $0.isShown }.map(\.window.frame)
        return WindowGeometry.snapped(frame, screens: screens, others: others)
    }

    func moveTo(x: Double, y: Double, preservingPositionExpressions: Bool = false) {
        guard x.isFinite, y.isFinite else { return }
        let size = window.frame.size
        let frame = WindowGeometry.frame(topLeftX: min(max(x, -1e6), 1e6), y: min(max(y, -1e6), 1e6), size: size,
                                         primaryHeight: primaryHeight)
        window.setFrameOrigin(frame.origin)
        windowMoved(preservingPositionExpressions: preservingPositionExpressions)
    }

    /// Top-left of the window in skin (top-left origin) coordinates.
    var topLeftPosition: (x: Double, y: Double) { WindowGeometry.topLeft(of: window.frame, primaryHeight: primaryHeight) }

    func showContextMenu(with event: NSEvent, in view: NSView) {
        app.skinSelection.beginMenuTracking()
        defer { app.skinSelection.endMenuTracking() }
        let forceDeveloperItems = event.modifierFlags.contains(.option)
        NSMenu.popUpContextMenu(
            app.skinMenu(for: self, includeCustomItems: true, forceDeveloperItems: forceDeveloperItems),
            with: event,
            for: view
        )
    }

    // MARK: NSWindowDelegate

    func windowDidBecomeKey(_ notification: Notification) {
        guard !isStopped else { return }
        runtime.send(.focus(true))
    }

    func windowDidResignKey(_ notification: Notification) {
        guard !isStopped else { return }
        runtime.send(.focus(false))
        app.skinSelection.focusDidChange(from: self)
    }

    /// Covered or uncovered: the runtime draws no frames while the window cannot be seen, and one when it can again.
    func windowDidChangeOcclusionState(_ notification: Notification) {
        publishFacts()
    }

    /// Whoever moved the window (a drag, a screen change, AppKit): the runtime hears of it.
    func windowDidMove(_ notification: Notification) {
        publishFacts()
    }

    func windowDidResize(_ notification: Notification) {
        publishFacts()
    }

    /// Another backing scale or colour space (the window moved to another display): the frames follow.
    func windowDidChangeBackingProperties(_ notification: Notification) {
        publishFacts()
    }

    func windowDidChangeScreenProfile(_ notification: Notification) {
        publishFacts()
    }

    func windowDidChangeScreen(_ notification: Notification) {
        publishFacts()
    }

    // MARK: Requests from the runtime

    /// Applies what the runtime asks of the main thread, in the order it asked.
    func apply(_ request: SkinRequest, from runtime: SkinRuntime) {
        if (retiredByLayout || runtime.isRetiredForLayout)
            && !(runtime.acceptsLayoutCloseActions && request.isClosingAction) {
            switch request {
            case .closed, .failed: break
            default:
                request.cancelCompletion()
                return
            }
        }
        switch request {
        case .loaded(let report):
            loaded(report)
        case .started(let report):
            started(report)
        case .failed(let error, let ticket):
            failed(error, ticket: ticket)
        case .closed(let ticket):
            closed(ticket: ticket)
        case .resize(let size, let zoom):
            resize(to: size, zoomFactor: zoom)
        case .zoomCompleted(let completion):
            completion?()
        case .glass(let regions):
            guard !isStopped else { return }
            glass.apply(regions, in: contentView, below: view, zoomFactor: runtime.snapshot.zoomFactor)
        case .window(let change):
            applyWindowChange(change)
        case .lifecycle(let bang), .ui(let bang), .system(let bang):
            applyHostBang(bang)
        case .fadeWindow(let from, let to):
            fadeWindow(from: from, to: to)
        case .open(let plan, let whileClosing):
            open(plan, whileClosing: whileClosing)
        case .forward(let bang, let config, let hops, let whileClosing):
            forward(bang, toConfig: config, hops: hops, whileClosing: whileClosing)
        case .companion(let companion):
            companions.apply(companion)
        case .mouseCapture(let request):
            if let request {
                app.mouseCapture.update(for: self, request: request)
            } else {
                app.mouseCapture.clear(for: self)
            }
        case .snapshotChanged(let changes):
            snapshotChanged(changes)
        }
    }

    /// The skin published a snapshot in which something changed that the main thread acts on.
    private func snapshotChanged(_ changes: SkinSnapshotChanges) {
        if changes.contains(.glass), !isStopped {
            let snapshot = runtime.snapshot
            glass.apply(snapshot.glass, in: contentView, below: view, zoomFactor: snapshot.zoomFactor)
        }
        if changes.contains(.selection) { view.updateSelectionOverlay() }
        if changes.contains(.textEditFocus) { focusTextEditIfNeeded() }
        if changes.contains(.toolTips) { view.updateToolTips() }
        // Also once the skin closed: it no longer wants anything.
        if changes.contains(.outsidePointerNeeds) { app.outsidePointer.needsChanged() }
        if !changes.isDisjoint(with: [.issues, .metadata]) { app.skinDetailsChanged() }
    }

    /// A newly focused field (including !TextEdit:Focus) receives typing without activating the application.
    /// Repeated draws and caret ticks do not take focus back from another window.
    var willFocusTextEdit: (() -> Void)?

    private func focusTextEditIfNeeded() {
        guard isStarted, !isStopped, !isHiddenByBang, !retiredByLayout, !runtime.isRetiredForLayout,
              runtime.snapshot.hasFocusedTextEdit else { return }
        willFocusTextEdit?()
        guard app.presentsWindows, window.isVisible else { return }
        window.makeKey()
        window.makeFirstResponder(view)
    }

    /// The skin's size changed: the window follows (its configured anchor stays). The frames go to the content layer
    /// from the skin's executor, which skips them while the window cannot be seen (energy: a skin hidden behind other
    /// windows, on a locked screen or ordered out is not drawn until it can be seen again; its measures keep updating).
    private func resize(to size: CGSize, zoomFactor: Double) {
        guard !isStopped else { return }
        let before = factsSequence
        if window.frame.size != size || windowZoomFactor != zoomFactor || zoomPositionOverride != nil {
            // Preserve an imported layout's anchor when the skin changes size.
            let top = window.frame.maxY
            var frame = NSRect(x: window.frame.minX, y: top - size.height, width: size.width, height: size.height)
            if let point = zoomPositionOverride {
                frame.origin = NSPoint(x: point.x, y: point.y - size.height)
            } else if let oldAnchor = WindowPosition.anchor(x: state.anchorX ?? "0", y: state.anchorY ?? "0",
                                                            size: window.frame.size, zoomFactor: windowZoomFactor),
                      let newAnchor = WindowPosition.anchor(x: state.anchorX ?? "0", y: state.anchorY ?? "0",
                                                            size: size, zoomFactor: zoomFactor) {
                // SavePosition=0 keeps a drag in this session, but resizing still uses the configured anchor.
                frame.origin.x += oldAnchor.x - newAnchor.x
                frame.origin.y -= oldAnchor.y - newAnchor.y
            }
            if zoomPositionOverride == nil && windowSettings.effectiveKeepOnScreen && window.isVisible {
                frame = keptOnScreen(frame)
            }
            windowZoomFactor = zoomFactor
            window.setFrame(frame, display: false)
            view.frame = NSRect(origin: .zero, size: size)
            if isStarted, app.sessionPositions[config.lowercased()] != nil {
                let point = topLeftPosition
                app.sessionPositions[config.lowercased()] = (point.x, point.y)
            }
        }
        view.updateToolTips()
        // Different requested sizes can round to the same frame. Acknowledge that actual frame even when AppKit
        // made no change; a delegate notification that already published it needs no second acknowledgement.
        if factsSequence == before { publishFacts(force: true) }
    }

    /// A bang the engine performed, or `*`, for other skins, sent with `hops` (the sender's).
    private func forward(_ bang: Bang, toConfig config: String, hops: Int, whileClosing: Bool) {
        func permitted() -> Bool {
            (!retiredByLayout && !runtime.isRetiredForLayout)
                || (whileClosing && runtime.acceptsLayoutCloseActions)
        }
        guard permitted() else { return }
        // `*`: the engine has already performed the bang on the sending skin; every other active skin follows.
        let everyone = SkinLibrary.normalizedConfigName(config) == "*"
        let sender = self.config
        if !everyone && app.isLoadPending(config) {
            let generation = app.lifecycleGeneration
            // `[!ActivateConfig X][!SetVariable V 1 X]`: X is loaded on the next run loop turn; the bang follows it.
            app.later { [self] app in
                guard permitted(), app.lifecycleGeneration == generation else { return }
                let now = app.controllers(forConfigArgument: config, current: nil).filter { !$0.isStopped }
                if now.isEmpty {
                    Log.write("!\(bang.name): config \"\(config)\" is not active", level: .warning, source: sender)
                }
                // On a later turn: the chain it came from has ended.
                for target in now { target.runtime.send(.bang(bang, from: sender, hops: 0)) }
            }
            return
        }
        let targets = app.controllers(forConfigArgument: config, current: self).filter { !everyone || $0 !== self }
        if targets.isEmpty && !everyone {
            Log.write("!\(bang.name): config \"\(config)\" is not active", level: .warning, source: sender)
        }
        // Skins can send bangs to each other from actions those bangs trigger (A's OnUpdateAction does
        // [!Update "B"], B's does [!Update "A"]): each skin's own guards count only its own nesting, so the chain
        // across skins is cut here.
        guard hops < SkinRuntime.maxHops else {
            Log.write("!\(bang.name) to \"\(config)\" ignored: skins keep triggering each other", level: .warning,
                      source: sender)
            return
        }
        for target in targets where !target.isStopped { target.runtime.send(.bang(bang, from: sender, hops: hops + 1)) }
    }

    // MARK: The window model

    /// One of the skin's own window changes, made in its window model already: the same happens to `AppState` and the
    /// panel, as the window bangs always did here. The windows are stacked again and the app hears of the settings once
    /// per batch (`AppController.batchingWindowChanges`). A move that comes while a press may drag the window waits for
    /// the release (`endDragPress`).
    private func applyWindowChange(_ change: SkinWindowChange) {
        guard !isStopped || (change.whileClosing && runtime.acceptsLayoutCloseActions) else { return }
        if case .move = change.operation, isDragPressActive {
            heldMove = change
            return
        }
        appliedModelSequence = max(appliedModelSequence, change.sequence)
        switch change.operation {
        case .move(let frame):
            let before = state
            let settings = change.model.settings
            let forceInitialSave = change.model.forceSaveInitialPosition && !hasStoredInitialPosition
            // Legacy saved x/y are top-left coordinates. Preserve their old anchor point before the first
            // anchor change gives them expressions; a session-only drag must never become that saved point.
            var legacyPosition: (x: String, y: String)?
            if before.windowX == nil, before.windowY == nil, let x = before.x, let y = before.y,
               ((before.anchorX ?? "0") != settings.anchorX || (before.anchorY ?? "0") != settings.anchorY) {
                legacyPosition = WindowPosition.moved(x: x, y: y, windowX: nil, windowY: nil,
                    anchorX: before.anchorX, anchorY: before.anchorY, skinSize: window.frame.size,
                    screens: screens, autoSelectScreen: before.autoSelectScreen, zoomFactor: windowZoomFactor)
            }
            app.state.update(config) {
                // A held move carries all preceding position/anchor bangs, even when its last bang is !Move.
                if let legacyPosition {
                    $0.windowX = legacyPosition.x
                    $0.windowY = legacyPosition.y
                }
                $0.anchorX = settings.anchorX
                $0.anchorY = settings.anchorY
                if forceInitialSave, !$0.savePosition, let initial = change.model.initialPositionExpressions {
                    $0.windowX = initial.x
                    $0.windowY = initial.y
                } else if ($0.savePosition || forceInitialSave),
                   settings.windowX != nil || settings.windowY != nil {
                    $0.windowX = settings.windowX
                    $0.windowY = settings.windowY
                }
            }
            let p = WindowGeometry.topLeft(of: frame, primaryHeight: primaryHeight)
            if isStopped, state.savePosition { app.state.update(config) { $0.x = p.x; $0.y = p.y } }
            moveTo(x: p.x, y: p.y, preservingPositionExpressions: change.bang == "setanchor")
            if forceInitialSave {
                if !state.savePosition {
                    if let initial = change.model.initialPositionExpressions,
                       let saved = WindowPosition.resolve(x: initial.x, y: initial.y,
                           anchorX: settings.anchorX, anchorY: settings.anchorY, skinSize: window.frame.size,
                           screens: screens, zoomFactor: windowZoomFactor) {
                        // Store the fallback point once without replacing the session position of a later held Move.
                        app.state.update(config) {
                            $0.file = file
                            $0.x = saved.x
                            $0.y = saved.y
                        }
                    }
                } else {
                    saveFrame(window.frame, force: true, preservingPositionExpressions: change.bang == "setanchor")
                }
                hasStoredInitialPosition = true
            }
        case .zPosition(let value):
            app.state.update(config) { $0.alwaysOnTop = value }
            applyWindowSettings()
            if isShown && app.presentsWindows { window.orderFrontRegardless() }
            // Skins sharing the new Position are stacked by load order again (as the menu and the Manage window do).
            app.windowChangesNeed(restack: true, settingsChanged: true)
        case .alpha(let value):
            clearFadedAlpha()
            app.state.update(config) { $0.alphaValue = value }
            applyWindowSettings()
            app.windowChangesNeed(settingsChanged: true)
        case .flag(let flag, let value):
            if change.model.settings.isSelected && flag.isTemporaryWhileSelected {
                // A late selection bang must not become a saved setting after deselection.
                if isSelected { selectedFlagOverrides[flag] = value }
            } else {
                app.state.update(config) { $0[keyPath: flag.state] = value }
            }
            applyWindowSettings()
            app.windowChangesNeed(settingsChanged: true)
            if flag == .keepOnScreen { windowMoved() }
        case .fadeDuration(let milliseconds):
            app.state.update(config) { $0.fadeDuration = milliseconds }
            applyWindowSettings()
            app.windowChangesNeed(settingsChanged: true)
        case .zoomFactor(let percent):
            app.state.update(config) { $0.zoomOverridePercent = percent }
            applyWindowSettings()
            app.windowChangesNeed(settingsChanged: true)
        case .hidden(let hidden, let fade):
            setHidden(hidden, fade: fade)
        }
        publishFacts()
    }

    /// A press on the skin that may drag its window (Draggable, no LeftMouseDownAction there…) began (`SkinView`).
    func beginDragPress() {
        isDragPressActive = true
    }

    /// That press ended; `moved`: it dragged the window. The window's place is saved after a drag; a move the skin made
    /// meanwhile is dropped (the drag wins) or, when the press did not drag, made now. The runtime hears where the window
    /// is either way.
    func endDragPress(moved: Bool, savePosition: Bool = true) {
        guard isDragPressActive else {
            if moved && savePosition { windowMoved() }
            return
        }
        isDragPressActive = false
        let held = heldMove
        heldMove = nil
        if let held { appliedModelSequence = max(appliedModelSequence, held.sequence) }
        if moved {
            if savePosition { windowMoved() }
        } else if let held, !isStopped {
            applyWindowChange(held)
        }
        publishFacts()
    }

    /// Self-tests: whether the window counts as shown and uncovered in the facts, although the headless tests never
    /// show it (nil: as it is). The frames follow the facts.
    var visibilityForTesting: Bool? {
        didSet { publishFacts() }
    }

    /// The window as this controller last told its runtime (`publishFacts`): its copy of the runtime's window model —
    /// the frame, screen and display, and the window settings. Kept once the skin stopped. Main thread.
    var publishedFacts: SkinWindowFacts? { sentFacts }

    private var isWindowOccluded: Bool {
        visibilityForTesting.map { !$0 }
            ?? (app.presentsWindows && window.isVisible ? !window.occlusionState.contains(.visible) : false)
    }

    /// What the window is now, for the runtime.
    var facts: SkinWindowFacts {
        SkinWindowFacts(frame: window.frame, screen: window.screen.flatMap { NSScreen.screens.firstIndex(of: $0) },
                        display: window.screen.flatMap(DesktopInputs.displayID(of:)),
                        isVisible: visibilityForTesting ?? window.occlusionState.contains(.visible),
                        isOccluded: isWindowOccluded,
                        isScreenLocked: app.isSessionOrScreenLocked,
                        isOrderedIn: visibilityForTesting ?? window.isVisible,
                        scale: window.backingScaleFactor, colorSpace: window.colorSpace?.cgColorSpace,
                        appearance: view.effectiveAppearance.name.rawValue, takesPointer: takesPointer,
                        settings: windowSettings,
                        frameZoomFactor: windowZoomFactor,
                        // While a move of the skin's waits, its model keeps that move and what came after it.
                        modelSequence: heldMove.map { min(appliedModelSequence, $0.sequence - 1) } ?? appliedModelSequence,
                        hasPlacedWindow: hasPlacedWindow,
                        sequence: factsSequence)
    }

    /// Tells the runtime what the window is (`SkinWindowFacts`) when that changed since it was last told: after every
    /// change the main thread makes or applies. With the main executor the model follows at once. The window's
    /// companions follow the window too. Until the skin started, only the first facts go (`holdsFacts`).
    func publishFacts(force: Bool = false) {
        guard owningApp != nil else { return }
        companions?.windowChanged()
        if holdsFacts && sentFacts != nil { return }
        var now = facts
        if !force, let sent = sentFacts, sent.hasSameValues(as: now) { return }
        factsSequence += 1
        now.sequence = factsSequence
        sentFacts = now
        runtime.send(.windowFacts(now))
    }

    /// Self-tests: what skins open goes here instead of to the workspace (nil: it opens). Main thread.
    static var opensForTesting: ((SkinExecutePlan) -> Void)?
    /// Self-tests: intercepts `!SetWallpaper` without changing the Mac's desktop picture. Main thread.
    static var setWallpaperForTesting: ((_ path: String, _ position: String) -> Void)?
    /// The destination of `!SetClip`. A headless test window can use a private pasteboard.
    lazy var setClipPasteboard = NSPasteboard.general

    /// `["target" arguments…]`: a web page, a file or an app opens.
    private func open(_ plan: SkinExecutePlan, whileClosing: Bool) {
        guard (!retiredByLayout && !runtime.isRetiredForLayout)
            || (whileClosing && runtime.acceptsLayoutCloseActions) else { return }
        if let hook = SkinWindowController.opensForTesting { return hook(plan) }
        switch plan {
        case .open(let url):
            NSWorkspace.shared.open(url)
        case .openFiles(let files, let app):
            NSWorkspace.shared.open(files, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        case .nothing, .unsupported:
            break
        }
    }

    // MARK: SkinRuntimeWindow

    /// What the runtime answers the engine for a bang left to the host (false: not supported on macOS), after asking
    /// the main thread to do it; for the self-tests.
    func handleHostBang(_ bang: Bang) -> Bool {
        runtime.skin(runtime.skin, handle: bang)
    }

    /// The window gets the mouse while it is on screen and does not let the mouse through (ClickThrough, OnHover=Hide
    /// while hovered). Asked when a move from elsewhere is delivered: !Hide orders the window out, and ClickThrough
    /// set during a press drops the pointer's leave, without SkinView ever reporting that the pointer left.
    var takesPointer: Bool {
        !isStopped && window.isVisible && !window.ignoresMouseEvents
    }

    // MARK: SkinCompanionHost

    var skinWindow: NSWindow { window }
    var skinContentView: NSView { contentView }
    var showsWindows: Bool { app.presentsWindows }

    /// What the runtime answers the engine (`SkinHost.skinWindowTakesPointer`); for the self-tests.
    func skinWindowTakesPointer(_ skin: Skin) -> Bool {
        runtime.skinWindowTakesPointer(skin)
    }

    /// A point in screen coordinates (AppKit's: bottom-left origin at the primary screen's corner, in points on every
    /// screen whatever its backing scale) in skin coordinates, as `SkinView` converts its own events: the view's
    /// top-left origin, and its scale if it had one.
    func skinPoint(fromScreen point: NSPoint) -> (x: Double, y: Double) {
        let p = view.convert(window.convertPoint(fromScreen: point), from: nil)
        let zoom = runtime.snapshot.zoomFactor
        return (Double(p.x) / zoom, Double(p.y) / zoom)
    }

    /// What `[target arguments…]` does (`SkinRuntime.executePlan`).
    typealias ExecutePlan = SkinExecutePlan

    static func executePlan(_ skin: Skin, target: String, arguments: [String]) -> ExecutePlan {
        SkinRuntime.executePlan(skin, target: target, arguments: arguments)
    }

    /// The environment of the live window (main thread): the Studio's instance of the widget reads its desktop copy's.
    var environment: SkinEnvironment {
        let s = state
        var environment = EnvironmentStore.shared.environment(
            windowFrame: window.frame, zPosition: s.alwaysOnTop, autoSelectScreen: s.autoSelectScreen,
            visible: !isHiddenByBang && !app.isSessionOrScreenLocked && !isWindowOccluded,
            zoomFactor: effectiveZoomFactor)
        environment.defaultZoomFactor = Double(app.state.defaultZoomPercent) / 100
        environment.forceDefaultZoom = isZoomForced
        return environment
    }

    /// A held move, or a size request preceding its position request, intentionally leaves the model ahead of the panel.
    /// SnapshotAudit asks this only for a runtime on the main executor.
    func liveEnvironment(for skin: Skin) -> SkinEnvironment? {
        heldMove == nil && appliedModelSequence >= runtime.model.sequence ? environment : nil
    }

    var liveTakesPointer: Bool? { takesPointer }

    func batchingWindowChanges(_ body: () -> Void) {
        app.batchingWindowChanges(body)
    }
}

/// The window half's old name, kept while the Studio and the self-tests still use it (until phase 5 of the threading
/// design).
typealias SkinController = SkinWindowController

/// When skin tooltips (ToolTipText) appear. Windows shows a tooltip after the double-click time, 0.5 s by default;
/// AppKit waits noticeably longer, more so while another app is in front, which is nearly always the case for skin
/// windows. `NSInitialToolTipDelay` (milliseconds) is AppKit's app-wide setting; it is registered as a default, so a
/// value the user set for all apps (`defaults write -g NSInitialToolTipDelay …`) still wins. Called from main.swift
/// before any tooltip is created.
enum SkinTooltips {
    static let initialDelayMilliseconds = 500

    /// How long the pointer rests over a meter before its tooltip appears (`SkinToolTipPresenter`).
    static var initialDelay: TimeInterval {
        Double(max(UserDefaults.standard.integer(forKey: "NSInitialToolTipDelay"), 0)) / 1000
    }

    static func registerDelay(in defaults: UserDefaults = .standard) {
        defaults.register(defaults: ["NSInitialToolTipDelay": initialDelayMilliseconds])
    }
}
