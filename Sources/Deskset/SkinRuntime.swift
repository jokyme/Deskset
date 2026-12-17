import AppKit
import DesksetCore
import DesksetRender

/// The half of a running skin that owns the `Skin` (docs/skin-threading.md §5.4): it is the skin's `SkinHost`, runs its
/// update clock, pause and wake, draws its frames (`frames`), handles the messages sent to it (`send`), publishes what
/// the main thread reads of the skin (`snapshot`) and asks the main thread for what only the main thread can do
/// (`request`). Everything here runs on the skin's executor, except reading the snapshot; the window half,
/// `SkinWindowController`, stays on the main thread and reaches the skin only through this object: messages, the
/// snapshot, or exclusive access (`exclusive`) where it still needs the live skin at once.
///
/// Every skin runs on the main executor so far (phase 2 of the design moves the desktop's skins to an engine thread
/// later), so messages and requests run inline and in the order they always did.
///
/// Its life is messages too: `.load` loads and starts the skin and reports `.loaded` and `.started` (or `.failed`) to the
/// main thread, which places and shows the window; `.close` runs OnCloseAction and reports `.closed`. Whoever must wait for the close
/// (quitting, the installer) waits for the runtime (`whenClosed`, `waitUntilClosed`), which outlives its window half if
/// need be.
///
/// The skin lives as long as the runtime and is let go of on its executor: when the runtime goes elsewhere (the window
/// half that held it went on the main thread while the skin runs on a thread of its own), the skin is handed to its
/// executor to be released there, with its measures, meters and plugins.
final class SkinRuntime: LiveSkinHost, SkinImageQueries {
    let config: String
    let file: String
    let fileURL: URL
    /// Peer messages are always queued in pool mode, also when both skins happen to share a worker.
    let defersPeerBangs: Bool
    /// The same activity spans Core work, runtime messages and drawing. Main-thread skins do not need a worker log.
    private let workActivity: SkinWorkWatchdog.Activity?
    /// The skin. Touch it only on its executor (`executor.isCurrent`, or inside `exclusive`).
    private(set) var skin: Skin!
    /// The main-thread side: the skin's window, or a test's stand-in. Not retained: it owns the runtime.
    weak var window: SkinRuntimeWindow?

    /// Where the skin runs: its executor.
    var executor: SkinExecutor { skin.executor }

    // What the executor owns.
    private var timer: SkinScheduledWork?
    private var textEditCaretTimer: SkinScheduledWork?
    /// A pending paste preserves the order of later input, even when its preceding copy came from another skin.
    private var textEditPasteRead: SkinTextClipboardRead?
    private var messagesAfterTextEditPaste: [SkinMessage] = []
    /// OnCloseAction is running, or has run.
    private(set) var isClosing = false
    /// The skin is closed: it takes no more messages.
    private(set) var isClosed = false
    private var updatesPaused = false
    /// The hops of the message being handled (0 for the skin's own work): what its bangs for other skins count from.
    private var currentHops = 0
    private var nextHostBangID = 0
    private var hostBangCompletions: [Int: (hops: Int, resume: () -> Void)] = [:]
    /// `!SendKey` added the shared media-key Accessibility note to this skin. Only the executor changes it.
    private var notedSendKeyAccessibility = false
    /// What the skin believes its window is (docs/skin-threading.md §8.1): its own window bangs change it at once, the
    /// main thread's facts after them. On the executor.
    private(set) var model = SkinWindowModel()
    /// Retained until a positioning bang succeeds or the controller acknowledges normal first placement.
    private var initialPlacement: SkinPlacementContext?
    /// The running skins, where the skin sends its bangs for other skins (nil: every such bang goes through the main
    /// thread, as for a runtime of the self-tests without an app).
    weak var directoryStore: SkinDirectoryStore?
    /// Loads this skin asked the main thread for (`!ActivateConfig`, `!ToggleConfig`) that the main thread has not
    /// scheduled yet, by lowercased config: until then a bang for that config goes behind them, through the main
    /// thread (the directory does not know of them yet). Only requests queued from another thread count.
    private let loadsInFlight = Guarded<[String: Int]>([:])
    /// Retirement distinguishes genuine close actions from old queued work, on every executor.
    private enum LayoutRetirement { case active, closing, finished }
    private let layoutRetirement = Guarded(LayoutRetirement.active)
    var isRetiredForLayout: Bool { layoutRetirement.current != .active }
    var acceptsLayoutCloseActions: Bool { layoutRetirement.current == .closing }
    func retireForLayout() { layoutRetirement.access { $0 = .closing } }
    func finishLayoutRetirement() { layoutRetirement.access { $0 = .finished } }
    private var permitsLayoutAction: Bool { !isRetiredForLayout || (isClosing && acceptsLayoutCloseActions) }
    /// Bangs for other skins dropped because a chain of skins triggering each other reached `maxHops`, and whether that
    /// was logged (once).
    private(set) var droppedHops = 0
    private(set) var hopLimitLogs = 0

    /// Told of every message right before it is handled, on the executor (self-tests).
    var messageObserver: ((SkinMessage) -> Void)?

    /// Draws the skin's frames at the end of its executor's turns and presents them through the window's content
    /// provider. On the executor.
    let frames: SkinFrameProducer
    /// The size the window was last asked to follow (`skinNeedsDisplay`). Not the window model's: AppKit rounds a
    /// window's frame to whole points, so a skin 130.3 points wide has a window 131 wide.
    private var requestedSize: CGSize?

    /// Most bangs one skin passes on to another inside a single chain (`[!Update B]` in A's OnUpdateAction, `[!Update
    /// A]` in B's…): the next one is dropped (and logged, once per skin).
    static let maxHops = 16

    /// A runtime for `file` of `config` under `skinsDirectory`, on `executor`, whose frames go to `content` (nil: none
    /// are drawn). Load it with `load()`, on the executor.
    init(config: String, file: String, skinsDirectory: URL, executor: SkinExecutor = MainSkinExecutor.shared,
         content: ContentProvider? = nil, defersPeerBangs: Bool = false,
         watchdog: SkinWorkWatchdog = .shared, system: SystemDataSource = SystemMonitor.shared) {
        self.config = config
        self.file = file
        self.defersPeerBangs = defersPeerBangs
        workActivity = executor is SkinThreadExecutor ? SkinWorkWatchdog.Activity(watchdog: watchdog, config: config) : nil
        fileURL = SkinLibrary.directory(for: config, root: skinsDirectory).appendingPathComponent(file)
        var owner: (() -> Skin?)?
        frames = SkinFrameProducer(provider: content, skin: { owner?() }, workActivity: workActivity)
        let skin = Skin(config: config, fileURL: fileURL, skinsDirectory: skinsDirectory, system: system,
                        host: self)
        skin.executor = executor
        self.skin = skin
        owner = { [weak self] in self?.skin }
        frames.start(on: executor)
    }

    deinit {
        timer?.cancel()
        textEditCaretTimer?.cancel()
        // Only the executor lets go of a skin (docs/skin-threading.md, phase 0: Lifetime).
        guard self.skin != nil, !self.skin.executor.isCurrent else { return }
        let executor = self.skin.executor
        let retained = Unmanaged.passRetained(self.skin)
        self.skin = nil
        executor.async { retained.release() }
    }

    // MARK: Loading

    /// What loading found: whether the skin registered fonts of its own, and its compatibility notes.
    struct LoadResult {
        var registeredFonts: Bool
        var issues: [String]
    }

    /// Loads the skin and registers its fonts (`@Resources/Fonts`). On the executor.
    func load(configState: SkinState? = nil) throws -> LoadResult {
        try skin.load()
        if !skin.isSupportedSyntaxVersion {
            throw NSError(domain: "DesksetSkinLoad", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Unsupported SyntaxVersion in skin"])
        }
        if !skin.isSupportedAppVersion {
            throw NSError(domain: "DesksetSkinLoad", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "Unsupported AppVersion=\(skin.settings.appVersion)"])
        }
        if let configState {
            skin.applyConfigGroups(group: configState.group, dragGroup: configState.dragGroup)
        }
        return LoadResult(registeredFonts: Fonts.registerFonts(for: skin), issues: skin.issues)
    }

    /// `SkinMessage.load`: loads the skin and starts it. The main thread hears that it loaded (`.loaded`: the settings a
    /// first load seeds, its fonts and notes), then what it needs to place and show the window (`.started`), or that
    /// the skin could not be loaded (`.failed`: the skin counts as closed). On the executor.
    private func start(_ order: SkinLoadOrder) {
        initialPlacement = order.placement
        // From here on messages sent on the executor run at once again (the load is the one running now).
        queueLock.lock()
        loadQueued = false
        queueLock.unlock()
        let loaded: LoadResult
        do {
            loaded = try load(configState: order.state)
        } catch {
            isClosing = true
            isClosed = true
            frames.stop()
            request(.failed(String(describing: error), ticket: order.ticket))
            markClosed()
            return
        }
        // A first load: the skin's Default… options seed its window settings (over what its own window bangs did while it
        // loaded, as the main thread seeds them over `AppState`), and StartHidden hides it. The main thread does the same
        // when it hears of the load; the model has them at once, before the first update, which may read
        // #CURRENTCONFIGZPOS#.
        let defaults = order.firstLoad ? skin.settings.windowDefaults : [:]
        if var placement = initialPlacement {
            placement.state = placement.state.seeded(with: defaults)
            func value(_ key: String) -> String? { defaults[key].flatMap { $0.isEmpty ? nil : $0 } }
            if value("WindowX") != nil || value("WindowY") != nil {
                placement.defaultPosition = (value("WindowX") ?? "0", value("WindowY") ?? "0",
                                             value("AnchorX") ?? "0", value("AnchorY") ?? "0")
            }
            initialPlacement = placement
        }
        if !defaults.isEmpty { model.settings = model.settings.seeded(with: defaults) }
        if order.state.seeded(with: defaults).startHidden { model.settings.hidden = true }
        request(.loaded(SkinLoadReport(windowDefaults: defaults, registeredFonts: loaded.registeredFonts,
                                       issues: loaded.issues)))
        skin.invalidateEnvironment()
        if model.settings.hidden {
            skin.visibilityDidChange(visible: isSkinVisible, hidden: true)
        }
        // A refresh: the Calc Counter "only resets when the skin is unloaded and then loaded again".
        if let previous = order.continuing { skin.continueCounter(at: previous.snapshot.counter) }
        // Paused (sleep, locked screens): the first update happens, the clock waits for the resume.
        updatesPaused = order.paused
        skin.update()
        startTimer()
        // A window about to be shown never shows before its skin has drawn (a skin that stays hidden draws when shown).
        if order.presentsWindows && !model.settings.hidden { frames.drawFirstFrame() }
        let snapshot = self.snapshot
        request(.started(SkinStartReport(size: snapshot.size, metadata: snapshot.metadata, ticket: order.ticket)))
    }

    // MARK: Messages

    /// Delivers a message: at once when the caller is on the runtime's executor (then the answer is the skin's: whether
    /// a mouse action was handled; true for other messages that were taken, false when the skin is closed), otherwise
    /// queued there, first in, first out (nil). A hover or window facts queued right behind the same kind, not run yet,
    /// replace it.
    ///
    /// Not at once while `.load` waits in the queue: a skin on the same thread (a bang from another skin, a timer) that
    /// finds this runtime in the directory before its load ran would otherwise reach a skin that has not loaded (its
    /// first update would not be the first, so OnRefreshAction would never run). Such a message goes behind the load, as
    /// a message from another thread does.
    @discardableResult
    func send(_ message: SkinMessage) -> Bool? {
        if executor.isCurrent && !isLoadQueued {
            noteAction(message)
            return handle(message)
        }
        enqueue(message)
        return nil
    }

    /// The messages queued and not run yet: the last one, when a later hover or window facts may replace it.
    private let queueLock = NSLock()
    private var coalescingTail: MessageBox?
    /// `.load` was queued and has not run yet (under `queueLock`).
    private var loadQueued = false

    /// Whether `.load` waits in the queue: set when it is queued (before the app lists the runtime in the directory),
    /// cleared when it runs. Any thread.
    var isLoadQueued: Bool {
        queueLock.lock()
        defer { queueLock.unlock() }
        return loadQueued
    }

    private final class MessageBox {
        var message: SkinMessage
        let coalesces: Bool

        init(_ message: SkinMessage) {
            self.message = message
            switch message {
            case .hover, .windowFacts: coalesces = true
            default: coalesces = false
            }
        }

        func takes(_ later: SkinMessage) -> Bool {
            switch (message, later) {
            case (.hover, .hover), (.windowFacts, .windowFacts): return true
            default: return false
            }
        }
    }

    private func enqueue(_ message: SkinMessage) {
        noteAction(message)
        queueLock.lock()
        defer { queueLock.unlock() }
        if let tail = coalescingTail, tail.takes(message) {
            tail.message = message
            return
        }
        let box = MessageBox(message)
        coalescingTail = box.coalesces ? box : nil
        if case .load = message { loadQueued = true }
        // The work holds the runtime (and so the skin) until it ran, as `Skin.async` does. Queued under the lock, so
        // the tail is always the last message queued.
        executor.async {
            self.queueLock.lock()
            if self.coalescingTail === box { self.coalescingTail = nil }
            let message = box.message
            self.queueLock.unlock()
            self.handle(message)
        }
    }

    private func noteAction(_ message: SkinMessage) {
        switch message {
        case .bang, .execute, .run, .prepareMenu, .hostBangCompleted, .update, .redraw: directoryStore?.noteAction()
        default: break
        }
    }

    @discardableResult
    private func handle(_ message: SkinMessage) -> Bool {
        var cancelledPasteMessages: [SkinMessage] = []
        defer {
            // Complete requests through their normal closed-runtime paths after close has finished.
            for message in cancelledPasteMessages {
                switch message {
                case .textEditClipboard, .patch, .setZoom, .prepareMenu: _ = handle(message)
                default: break
                }
            }
        }
        if textEditPasteRead != nil {
            switch message {
            case .textEditPasteResolved:
                break
            case .close:
                textEditPasteRead = nil
                cancelledPasteMessages = messagesAfterTextEditPaste
                messagesAfterTextEditPaste = []
            default:
                messagesAfterTextEditPaste.append(message)
                return true
            }
        }
        workActivity?.begin()
        defer { workActivity?.end() }
        messageObserver?(message)
        switch message {
        case .mirrorInput(let mirror):
            skin.inputMirror = mirror
            return true
        case .windowFacts(let facts):
            let wasHidden = model.settings.hidden
            let wasSkinVisible = isSkinVisible
            let oldSettings = model.settings
            let oldZoom = model.settings.zoomFactor
            model.take(facts)
            if model.facts?.hasPlacedWindow == true { initialPlacement = nil }
            frames.take(model.facts)
            skin.hostFactsChanged()
            if oldSettings != model.settings {
                skin.applyHostZoomFactor(model.settings.zoomOverridePercent.map { Double($0) / 100 },
                                         previousEffectiveZoomFactor: oldZoom)
            }
            let nowSkinVisible = isSkinVisible
            if nowSkinVisible != wasSkinVisible || model.settings.hidden != wasHidden {
                skin.visibilityDidChange(visible: nowSkinVisible, hidden: model.settings.hidden)
                if skin.settings.invisibleUpdate != nil {
                    startTimer()
                }
                if nowSkinVisible && !wasSkinVisible && skin.settings.invisibleUpdate != nil
                    && !updatesPaused && SkinRuntime.updateInterval(skin.effectiveUpdate) != nil
                    && skin.canRunVisibilityUpdate {
                    skin.update()
                }
            }
            return true
        case .setZoom(let percent, let completion):
            if !isClosed {
                let value = percent.map { NumberFormatting.plain(Double(min(max($0, 10), 500)) / 100, maxDecimals: 2) }
                    ?? "Default"
                ownWindowBang(Bang(name: "setzoomfactor", args: [value]))
            }
            request(.zoomCompleted(completion))
            return true
        case .patch(let sources, let done):
            // Answered whatever happens: the Studio waits for it to move the window or load the widget again.
            guard !isClosed else {
                done(.needsReload(.closed), 0)
                return false
            }
            let start = DispatchTime.now().uptimeNanoseconds
            let result = StudioSignposts.interval("desktop.patch") { skin.patch(sources: sources) }
            done(result, Double(DispatchTime.now().uptimeNanoseconds &- start) / 1e6)
            return true
        default:
            break
        }
        guard !isClosed else {
            if case .textEditClipboard(_, let reply) = message { reply(nil) }
            if case .prepareMenu(let host) = message { host.complete() }
            return false
        }
        switch message {
        case .mouse(let kind, let x, let y):
            return skin.mouseEvent(kind, x: x, y: y)
        case .pressCancelled:
            skin.cancelMousePress()
        case .scroll(let kind, let x, let y):
            skin.pointerEvent(.scrolled(kind), x: x, y: y)
            guard !isClosed else { return false }
            return skin.mouseEvent(kind, x: x, y: y)
        case .pointer(let event, let x, let y):
            skin.pointerEvent(event, x: x, y: y)
        case .outsidePointer(let event, let x, let y):
            skin.outsidePointerEvent(event, x: x, y: y)
        case .completeMouseCapture(let measureName, let button, let skinX, let skinY, let screenX, let screenY):
            skin.completeMouseCapture(measureName: measureName, button: button, skinX: skinX, skinY: skinY,
                                      screenPoint: (screenX, screenY))
        case .cancelMouseCapture(let measureName):
            skin.cancelMouseCapture(measureName: measureName)
        case .hover(let x, let y):
            skin.mouseMoved(x: x, y: y)
        case .exited:
            skin.mouseExited()
        case .focus(let focused):
            skin.focusChanged(focused)
        case .fileDrag(let phase, let files, let x, let y):
            return skin.fileDragEvent(phase, files: files, x: x, y: y)
        case .key(let input):
            guard !isRetiredForLayout else { return false }
            return skin.keyEvent(input)
        case .textEditMouseDown(let x, let y, let extending):
            guard !isRetiredForLayout else { return false }
            return skin.mouseEvent(.leftDown, x: x, y: y, extendingTextSelection: extending)
        case .textEditSelection(let phase, let x, let y):
            guard !isRetiredForLayout else { return false }
            return skin.textEditSelection(phase, x: x, y: y)
        case .textEditClipboard(let cut, let reply):
            guard !isRetiredForLayout else { reply(nil); return false }
            reply(skin.textEditClipboard(cut: cut))
        case .textEditPaste(let value):
            guard !isRetiredForLayout else { return false }
            return skin.textEditPaste(value)
        case .textEditPastePending(let read):
            textEditPasteRead = read
            read.whenReady { [weak self, weak read] value in
                guard let self, let read else { return }
                self.send(.textEditPasteResolved(read, value))
            }
        case .textEditPasteResolved(let read, let value):
            guard textEditPasteRead === read else { return false }
            textEditPasteRead = nil
            if let value, !isRetiredForLayout { _ = skin.textEditPaste(value) }
            let waiting = messagesAfterTextEditPaste
            messagesAfterTextEditPaste = []
            for message in waiting { _ = handle(message) }
        case .bang(let bang, _, let hops):
            withHops(hops) {
                // A window bang goes to the window model (the skin's actions never see it, as before); any other bang
                // to the skin.
                if HostBangs.kind(of: bang.name) == .window {
                    windowBang(bang)
                } else {
                    skin.performSent(bang)
                }
            }
        case .execute(let action, let section):
            skin.executeInput(action, from: section.flatMap { skin.section(named: $0) })
        case .run(let action):
            skin.execute(action, from: nil)
        case .prepareMenu(var host):
            guard permitsLayoutAction else {
                host.complete()
                return false
            }
            withHops(host.hops) {
                host.preparedMenu = capturePreparedMenu(for: host.bang.name)
                request(.ui(host))
            }
        case .hostBangCompleted(let id):
            if let pending = hostBangCompletions.removeValue(forKey: id) {
                withHops(pending.hops, pending.resume)
            }
        case .inputTextAnswered(let id, let text):
            inputTextAnswers.removeValue(forKey: id)?(text)
        case .fileTrashAnswered(let id, let confirmed):
            fileTrashAnswers.removeValue(forKey: id)?(confirmed && !isClosing && !isRetiredForLayout)
        case .windowSettled(let id):
            windowFollowers[id]?()
        case .preview(let sections, let variables):
            if !variables.isEmpty { skin.previewVariables(variables) }
            for (section, values) in sections { skin.preview(section: section, values) }
        case .endPreview:
            skin.endPreview()
        case .load(let order):
            start(order)
        case .start:
            if model.settings.hidden {
                skin.visibilityDidChange(visible: isSkinVisible, hidden: true)
            }
            skin.update()
            startTimer()
        case .update(let hops):
            withHops(hops) { skin.update() }
        case .redraw:
            skin.redraw()
        case .pause:
            pause()
        case .resume(let updateNow):
            resume(updateNow: updateNow)
        case .wake:
            wake()
        case .fontsChanged:
            skin.fontsDidChange()
        case .appearanceChanged:
            skin.appearanceDidChange()
        case .displayMetricsChanged:
            skin.displayMetricsDidChange()
        case .close(_, let ticket):
            close(ticket: ticket)
        case .firstFrame:
            frames.drawFirstFrame()
        case .frameWanted:
            frames.setNeedsFrame()
        case .mirrorInput, .windowFacts, .setZoom, .patch:
            break
        }
        return true
    }

    private func withHops(_ hops: Int, _ body: () -> Void) {
        let saved = currentHops
        currentHops = hops
        defer { currentHops = saved }
        body()
    }

    // MARK: The snapshot

    /// The snapshot the main thread reads, swapped under `snapshotLock`.
    private let snapshotLock = NSLock()
    private var publishedSnapshot = SkinSnapshot()
    /// The executor's copy of the last snapshot published, and the skin's snapshot generation it was built at.
    private var ownSnapshot = SkinSnapshot()
    private var builtGeneration: Int?
    private var isPublishing = false

    /// What the main thread reads of the skin (see `SkinSnapshot`): as of the skin's last piece of work. Any thread. On
    /// the skin's executor what changed since is published first, so a reader there (on the main thread for a skin of
    /// the main executor) always reads the skin as it is.
    var snapshot: SkinSnapshot {
        if let skin, skin.executor.isCurrent { publishSnapshot() }
        snapshotLock.lock()
        defer { snapshotLock.unlock() }
        return publishedSnapshot
    }

    /// Publishes the snapshot that follows the skin's last piece of work (`SkinSnapshot.next`) when anything in it
    /// changed, and asks the main thread to act on what it acts on (`.snapshotChanged`). On the executor: after every
    /// piece of the skin's work (`skinDidFinishWork`), and before a read there.
    func publishSnapshot() {
        guard let skin, !isPublishing else { return }
        isPublishing = true
        defer { isPublishing = false }
        let old = ownSnapshot
        guard let next = SkinSnapshot.next(after: old, of: skin, builtGeneration: &builtGeneration) else { return }
        ownSnapshot = next
        snapshotLock.lock()
        publishedSnapshot = next
        snapshotLock.unlock()
        let changes = next.changes(from: old)
        if !changes.isEmpty { request(.snapshotChanged(changes)) }
    }

    // MARK: Exclusive access

    /// How long the main thread waits for a skin on another thread to park by default, where it still needs the live
    /// skin (the snapshot answers the window's mouse questions).
    static let defaultExclusiveTimeout: TimeInterval = 0.25

    /// Runs `body` with the live skin while its own work waits (`SkinExecutor.exclusive`): at once on the executor,
    /// nil when a skin on another thread does not park within `timeout`.
    @discardableResult
    func exclusive<T>(timeout: TimeInterval = SkinRuntime.defaultExclusiveTimeout, _ body: (Skin) -> T) -> T? {
        let skin: Skin = self.skin
        return skin.executor.exclusive(timeout: timeout) { body(skin) }
    }

    /// Runs `body` on the main thread once the work the skin's executor has now — the piece it is running and what is
    /// queued behind it — has run, so the snapshot counts what that work did: at once on the executor. Main thread.
    func whenCaughtUp(_ body: @escaping () -> Void) {
        if executor.isCurrent { return body() }
        executor.async { DispatchQueue.main.async(execute: body) }
    }

    // MARK: Requests

    /// Asks the main thread: at once when on it, else queued there in order.
    func request(_ request: SkinRequest) {
        guard permitsAfterLayoutRetirement(request) else {
            request.cancelCompletion()
            return
        }
        switch request {
        case .window, .lifecycle, .ui, .system, .open, .forward, .fadeWindow: directoryStore?.noteAction()
        default: break
        }
        if Thread.isMainThread {
            applyToWindow(request)
            return
        }
        // A load the main thread has not scheduled yet: bangs for that config wait for it (`isLoadPending`).
        let load = SkinRuntime.configLoaded(by: request)
        if let load { loadsInFlight.access { $0[load, default: 0] += 1 } }
        DispatchQueue.main.async { [weak self] in
            guard let self else {
                request.cancelCompletion()
                return
            }
            if self.permitsAfterLayoutRetirement(request) {
                self.applyToWindow(request)
            } else {
                request.cancelCompletion()
            }
            if let load {
                self.loadsInFlight.access {
                    let left = ($0[load] ?? 1) - 1
                    $0[load] = left > 0 ? left : nil
                }
            }
        }
    }

    /// Headless runtimes cannot ask for confirmation; they deny the operation through the same reply channel.
    private func applyToWindow(_ request: SkinRequest) {
        if let window {
            window.apply(request, from: self)
        } else if case .companion(.confirmFileTrash(let id, _)) = request {
            send(.fileTrashAnswered(id: id, confirmed: false))
        } else {
            request.cancelCompletion()
        }
    }

    /// Closing notifications settle the old lifecycle; marked close actions finish before its barrier completes.
    private func permitsAfterLayoutRetirement(_ request: SkinRequest) -> Bool {
        guard isRetiredForLayout else { return true }
        switch request {
        case .closed, .failed: return true
        default: return acceptsLayoutCloseActions && request.isClosingAction
        }
    }

    /// The config (lowercased) a lifecycle request may load: !ActivateConfig and !ToggleConfig.
    private static func configLoaded(by request: SkinRequest) -> String? {
        guard case .lifecycle(let host) = request, host.bang.name == "activateconfig" || host.bang.name == "toggleconfig",
              let raw = host.bang.args.first else { return nil }
        let name = SkinLibrary.normalizedConfigName(raw).lowercased()
        return name.isEmpty ? nil : name
    }

    // MARK: Bangs for other skins

    /// Reads the skins' directory together with whether a bang for `config` must wait behind a load: one the directory
    /// knows of, or one this skin asked for that the main thread has not scheduled yet.
    /// `loadsInFlight` must be read before `directoryStore.directory` to match the main thread's handoff order
    /// (`applyToWindow` publishes `pendingLoads` to `directoryStore` before clearing `loadsInFlight`), so a reader
    /// never observes both a pre-publish directory and a cleared in-flight count.
    private func directorySnapshot(for config: String) -> (directory: SkinDirectory, loadPending: Bool)? {
        let key = SkinLibrary.normalizedConfigName(config).lowercased()
        let inFlight = loadsInFlight.access { $0[key] != nil }
        guard let directory = directoryStore?.directory else { return nil }
        return (directory, inFlight || directory.isLoadPending(config))
    }

    /// Hands `message` (made with the hops it carries) to another skin's runtime. Pool mode always queues peer bangs,
    /// so their ordering does not depend on worker placement. Other modes deliver inline on the same executor. A
    /// chain of skins triggering each other stops at `maxHops`: the bang is dropped and logged, once per skin.
    @discardableResult
    private func deliver(_ bang: String, to target: SkinRuntime, _ message: (_ hops: Int) -> SkinMessage) -> Bool {
        guard permitsLayoutAction, !target.isRetiredForLayout else { return false }
        guard currentHops < SkinRuntime.maxHops else {
            droppedHops += 1
            if hopLimitLogs == 0 {
                hopLimitLogs += 1
                Log.write("!\(bang) to \"\(target.config)\" ignored: skins keep triggering each other", level: .warning,
                          source: config)
            }
            return false
        }
        let value = message(currentHops + 1)
        if target !== self && (defersPeerBangs || target.defersPeerBangs) {
            target.enqueue(value)
        } else {
            target.send(value)
        }
        return true
    }

    /// Sends a bang the engine performed to the config `name` (not this one): straight to its runtime when it runs; to
    /// the main thread when it is loading (the bang follows the load) or not running (the main thread says so in the
    /// log), or without a directory.
    private func send(_ bang: Bang, toConfig name: String) {
        guard permitsLayoutAction else { return }
        if let state = directorySnapshot(for: name), !state.loadPending,
           let target = state.directory.runtime(for: name) {
            deliver(bang.name, to: target) { .bang(bang, from: config, hops: $0) }
        } else {
            request(.forward(bang, toConfig: name, hops: currentHops, whileClosing: isClosing))
        }
    }

    /// The skins of a skin group, in load order (without a directory: this one, when it is in the group).
    private func groupMembers(_ group: String) -> [SkinRuntime] {
        if let directory = directoryStore?.directory { return directory.runtimes(inGroup: group) }
        return snapshot.isInSkinGroup(group) ? [self] : []
    }

    /// A window bang (`SkinWindowBangs`): this skin's own changes its window model at once; the others' go to their
    /// runtimes (a skin group, `*` and a config by name are resolved here, in load order). On the main thread the
    /// windows are stacked again and the app hears of the changed settings once, after all of them.
    private func windowBang(_ bang: Bang) {
        guard permitsLayoutAction else { return }
        guard let (targets, member) = SkinWindowBangs.targets(of: bang) else { return }
        inWindowBatch {
            switch targets {
            case .own:
                ownWindowBang(member)
            case .config(let name) where name == "*":
                guard let directory = directoryStore?.directory else {
                    ownWindowBang(member)
                    request(.forward(member, toConfig: "*", hops: currentHops, whileClosing: isClosing))
                    return
                }
                for target in directory.runtimes {
                    if target === self {
                        ownWindowBang(member)
                    } else {
                        deliver(member.name, to: target) { .bang(member, from: config, hops: $0) }
                    }
                }
            case .config(let name):
                if name.caseInsensitiveCompare(config) == .orderedSame && !isRetiredForLayout {
                    ownWindowBang(member)
                } else if let state = directorySnapshot(for: name), state.directory.runtime(for: name) == nil,
                          !state.loadPending {
                    // A config that does not run and is not loading: nothing happens (nor is it logged).
                } else {
                    send(member, toConfig: name)
                }
            case .group(let group):
                guard directoryStore?.directory != nil else {
                    request(.forward(member, toConfig: "Group=\(group)", hops: currentHops, whileClosing: isClosing))
                    return
                }
                for target in groupMembers(group) {
                    if target === self {
                        ownWindowBang(member)
                    } else {
                        deliver(member.name, to: target) { .bang(member, from: config, hops: $0) }
                    }
                }
            }
        }
    }

    /// One of the skin's own window bangs: the model changes at once, then the main thread is asked to do the same.
    private func ownWindowBang(_ bang: Bang) {
        guard !isClosed else { return }
        let previousZoom = model.settings.zoomFactor
        let isPosition = bang.name == "move" || bang.name == "setwindowposition" || bang.name == "setanchor"
        let screens = EnvironmentStore.shared.currentScreens
        var candidate = model
        var size: CGSize?
        let zoom = skin.effectiveZoomFactor
        if isPosition {
            let currentSize = SkinRuntime.scaledWindowSize(width: skin.width, height: skin.height, zoomFactor: zoom)
            if currentSize != requestedSize || candidate.frameZoomFactor != zoom {
                size = currentSize
                candidate.resize(to: currentSize, zoomFactor: zoom, screens: screens)
            }
            if bang.name == "setanchor", let placement = initialPlacement,
               candidate.facts?.hasPlacedWindow != true {
                candidate.seedPlacement(placement.resolve(settings: candidate.settings, size: currentSize,
                    screens: screens, zoomFactor: zoom), zoomFactor: zoom, screens: screens)
            }
        }
        let wasHidden = model.settings.hidden
        let wasSkinVisible = isSkinVisible
        guard var change = candidate.apply(bang, screens: screens) else { return }
        model = candidate
        if isPosition { initialPlacement = nil }
        change.whileClosing = isClosing
        skin.invalidateEnvironment()
        let nowSkinVisible = isSkinVisible
        if let size {
            requestedSize = size
            request(.resize(size, zoomFactor: zoom))
        }
        // Shown: a window that has not drawn yet (StartHidden) has its first frame before the main thread orders it
        // in, as at the start, wherever the skin runs.
        if !Thread.isMainThread, case .hidden(false, _) = change.operation { frames.drawFirstFrame() }
        request(.window(change))
        if case .zoomFactor(let percent) = change.operation {
            skin.applyHostZoomFactor(percent.map { Double($0) / 100 }, previousEffectiveZoomFactor: previousZoom)
        }
        if Thread.isMainThread, case .hidden(false, _) = change.operation { frames.drawFirstFrame() }
        if nowSkinVisible != wasSkinVisible || model.settings.hidden != wasHidden {
            skin.visibilityDidChange(visible: nowSkinVisible, hidden: model.settings.hidden)
        }
        if case .hidden = change.operation, skin.settings.invisibleUpdate != nil {
            startTimer()
        }
        if nowSkinVisible && !wasSkinVisible && skin.settings.invisibleUpdate != nil
            && !updatesPaused && SkinRuntime.updateInterval(skin.effectiveUpdate) != nil
            && skin.canRunVisibilityUpdate {
            skin.update()
        }
    }

    /// Self-tests whose controller loads synchronously and starts separately use the same placement inputs.
    func prepareInitialPlacement(_ placement: SkinPlacementContext) {
        precondition(executor.isCurrent)
        initialPlacement = placement
    }

    /// Runs `body` as one batch of window changes on the main thread (`SkinRuntimeWindow.batchingWindowChanges`).
    private func inWindowBatch(_ body: () -> Void) {
        if Thread.isMainThread, let window {
            window.batchingWindowChanges(body)
        } else {
            body()
        }
    }

    /// !UpdateGroup, !RedrawGroup, !SetVariableGroup and the skin group mouse bangs: for each skin of the group, in load
    /// order (this one too when it is in the group, at once).
    private func groupBang(_ bang: Bang) {
        guard permitsLayoutAction else { return }
        let a = bang.args
        func arg(_ i: Int) -> String { i < a.count ? a[i].trimmingCharacters(in: .whitespaces) : "" }
        func each(_ group: String, _ message: (_ hops: Int) -> SkinMessage) {
            for target in groupMembers(group) {
                if target === self {
                    send(message(currentHops))
                } else {
                    deliver(bang.name, to: target, message)
                }
            }
        }
        let sender = config
        switch bang.name {
        case "disablemouseactionskingroup", "clearmouseactionskingroup", "enablemouseactionskingroup",
             "togglemouseactionskingroup":
            // "operate on the [Rainmeter] section of a named Group of skins": !XMouseAction Rainmeter MouseActions in
            // each skin of the group.
            let local = Bang(name: String(bang.name.dropLast("skingroup".count)), args: ["Rainmeter", a.first ?? ""],
                             literalArguments: bang.literalArguments.contains(0) ? [1] : [])
            each(arg(1)) { .bang(local, from: sender, hops: $0) }
        case "updategroup":
            each(arg(0)) { .update(hops: $0) }
        case "redrawgroup":
            each(arg(0)) { _ in .redraw }
        case "setvariablegroup":
            // !SetVariableGroup Variable Value Group
            let local = Bang(name: "setvariable", args: [arg(0), a.count > 1 ? a[1] : ""],
                             literalArguments: bang.literalArguments.filter { $0 < 2 })
            each(arg(2)) { .bang(local, from: sender, hops: $0) }
        default:
            break
        }
    }

    // MARK: The update clock

    /// `Update` in ms → timer interval: negative means "update once" (manual: `Update=-1`), otherwise at least 16 ms
    /// ("minimum effective value is 16").
    static func updateInterval(_ milliseconds: Int) -> TimeInterval? {
        milliseconds < 0 ? nil : Double(max(milliseconds, 16)) / 1000
    }

    /// Timer slack that lets macOS coalesce wake-ups (Apple suggests at least 10%); capped so slow skins still tick
    /// on time.
    static func timerTolerance(_ interval: TimeInterval) -> TimeInterval {
        min(interval * 0.1, 0.5)
    }

    /// The update clock is skin work, so it runs on the skin's executor (on the main thread: a Foundation timer in the
    /// common modes, which keeps skins updating while a menu is open).
    private func startTimer() {
        timer?.cancel()
        timer = nil
        guard !isClosed, !updatesPaused, let interval = SkinRuntime.updateInterval(skin.effectiveUpdate) else { return }
        let update = { [weak self] in
            guard let self, !self.isClosed else { return }
            self.skin.update()
        }
        let leeway = SkinRuntime.timerTolerance(interval)
        if let executor = skin.executor as? SkinThreadExecutor {
            timer = executor.updateScheduler.schedule(interval: interval, leeway: leeway, update)
        } else {
            timer = skin.executor.timer(interval: interval, leeway: leeway, repeats: true, update)
        }
    }

    private func syncTextEditCaretTimer() {
        let needed = !isClosing && !isClosed && !updatesPaused && !isRetiredForLayout && skin.hasFocusedTextEdit
        guard needed else {
            textEditCaretTimer?.cancel()
            textEditCaretTimer = nil
            return
        }
        guard textEditCaretTimer == nil else { return }
        textEditCaretTimer = skin.executor.timer(interval: 0.5, leeway: 0.05, repeats: true) { [weak self] in
            guard let self else { return }
            guard !self.isClosed, !self.isClosing, !self.updatesPaused, !self.isRetiredForLayout,
                  self.skin.hasFocusedTextEdit else { self.syncTextEditCaretTimer(); return }
            self.skin.blinkTextEditCaret()
        }
    }

    /// Sleep / screens asleep / session switched away: no updates and no drawing.
    private func pause() {
        guard !updatesPaused else { return }
        updatesPaused = true
        timer?.cancel()
        timer = nil
        syncTextEditCaretTimer()
    }

    /// `updateNow`: catch up at once. Skins with `Update=-1` ("update only once on load or refresh") are not updated:
    /// they have nothing to catch up on, and an extra update would run their OnUpdateAction again.
    private func resume(updateNow: Bool) {
        guard updatesPaused, !isClosed else { return }
        updatesPaused = false
        if updateNow && SkinRuntime.updateInterval(skin.effectiveUpdate) != nil { skin.update() }
        startTimer()
        syncTextEditCaretTimer()
    }

    /// The Mac woke from sleep: the engine runs OnWakeAction at the end of the next update ("Action to execute when
    /// Windows returns from the sleep or hibernate states"; at once for Update=-1 skins), which happens right away.
    private func wake() {
        skin.systemDidWake()
        guard !isClosed else { return }
        if updatesPaused {
            resume(updateNow: true)
        } else if SkinRuntime.updateInterval(skin.effectiveUpdate) != nil {
            skin.update()
        }
    }

    /// Stops the clock and closes the skin: OnCloseAction runs while the skin can still handle bangs (it cannot reload
    /// or unload itself any more). Then the main thread hears of it (`.closed`, with the ticket of the reload the close is
    /// part of), and whoever waits for the close.
    private func close(ticket: SkinReloadTicket?) {
        guard !isClosing else { return }
        timer?.cancel()
        timer = nil
        isClosing = true
        syncTextEditCaretTimer()
        skin.close()
        isClosed = true
        // The window fades out with the last frame.
        frames.stop()
        // An InputText box still open answers nobody, and the window's moves are followed for nobody.
        inputTextAnswers = [:]
        fileTrashAnswers = [:]
        windowFollowers = [:]
        hostBangCompletions = [:]
        // What the skin that replaces it goes on from (its Calc Counter), whatever thread that one runs on.
        publishSnapshot()
        request(.closed(ticket))
        markClosed()
    }

    // MARK: Closed

    private let closedCondition = NSCondition()
    private var hasClosed = false
    private var closedWaiters: [() -> Void] = []

    /// The skin has closed (OnCloseAction ran) or could not be loaded. Any thread.
    var didClose: Bool {
        closedCondition.lock()
        defer { closedCondition.unlock() }
        return hasClosed
    }

    /// Runs `body` on the main thread once the skin has closed or could not be loaded: at once when it has. The
    /// runtime keeps the waiters, so they run even when the window half has gone meanwhile. Main thread.
    func whenClosed(_ body: @escaping () -> Void) {
        closedCondition.lock()
        let closed = hasClosed
        if !closed { closedWaiters.append(body) }
        closedCondition.unlock()
        if closed { body() }
    }

    /// Waits until the skin has closed, at most until `deadline`; true when it closed. Quitting waits with it (the
    /// skin's thread never waits for the main thread, so it can close meanwhile).
    func waitUntilClosed(before deadline: Date) -> Bool {
        closedCondition.lock()
        defer { closedCondition.unlock() }
        while !hasClosed {
            if !closedCondition.wait(until: deadline) { return hasClosed }
        }
        return true
    }

    private func markClosed() {
        closedCondition.lock()
        hasClosed = true
        let waiters = closedWaiters
        closedWaiters = []
        closedCondition.broadcast()
        closedCondition.unlock()
        guard !waiters.isEmpty else { return }
        if Thread.isMainThread {
            waiters.forEach { $0() }
        } else {
            DispatchQueue.main.async { waiters.forEach { $0() } }
        }
    }

    // MARK: Window companions

    /// The InputText boxes open for the skin's measures, by id: what each measure does with the answer.
    private var inputTextAnswers: [Int: (String?) -> Void] = [:]
    /// Pending file-trash confirmations. Answers are consumed only on this runtime's executor.
    private var fileTrashAnswers: [Int: (Bool) -> Void] = [:]
    /// What each watch of the window's moves calls once they stopped, by id.
    private var windowFollowers: [Int: () -> Void] = [:]
    private var lastCompanionID = 0

    // MARK: LiveSkinHost

    /// Updates stopped by a pause (sleep, locked screens) until a resume: the runtime's own.
    var areUpdatesPaused: Bool { updatesPaused }

    /// The display the window is on, as its facts last said.
    var windowDisplay: CGDirectDisplayID? { model.facts?.display }

    // MARK: SkinHost

    func skin(_ skin: Skin, confirmFileTrash paths: [String], answered: @escaping (Bool) -> Void) {
        HostCallAudit.note(self, "confirmFileTrash")
        guard skin === self.skin, !isClosing, !isClosed, !isRetiredForLayout, !paths.isEmpty else {
            answered(false)
            return
        }
        lastCompanionID += 1
        let id = lastCompanionID
        fileTrashAnswers[id] = answered
        request(.companion(.confirmFileTrash(id: id, paths: paths)))
    }

    /// The skin redrew: a frame at the end of the turn (`frames`). A new size goes to the window model at once (the skin
    /// reads it right away) and to the main thread, which resizes the window with its top-left corner fixed; the frame
    /// of the new size goes to the content layer, which clips it or leaves a margin until the window follows, never
    /// stretching it.
    func skinNeedsDisplay(_ skin: Skin) {
        HostCallAudit.note(self, "skinNeedsDisplay")
        guard !isClosed else { return }
        let size = SkinRuntime.scaledWindowSize(width: skin.width, height: skin.height, zoomFactor: skin.effectiveZoomFactor)
        if size != requestedSize || model.frameZoomFactor != skin.effectiveZoomFactor {
            requestedSize = size
            model.resize(to: size, zoomFactor: skin.effectiveZoomFactor, screens: EnvironmentStore.shared.currentScreens)
            request(.resize(size, zoomFactor: skin.effectiveZoomFactor))
        }
        frames.setNeedsFrame()
    }

    /// Largest window side in points: guards against skins whose size formulas explode.
    static let maxWindowSide: CGFloat = 8192

    /// The window size for a skin size: at least 1 point, at most `maxWindowSide`.
    static func windowSize(width: Double, height: Double) -> CGSize {
        func side(_ v: Double) -> CGFloat {
            guard v.isFinite else { return 1 }
            return min(max(CGFloat(v), 1), maxWindowSide)
        }
        return CGSize(width: side(width), height: side(height))
    }

    /// Logical skin dimensions scaled in points; the display's backing scale is applied only by the renderer.
    static func scaledWindowSize(width: Double, height: Double, zoomFactor: Double) -> CGSize {
        let zoom = zoomFactor.isFinite ? min(max(zoomFactor, 0.1), 5) : 1
        return windowSize(width: width * zoom, height: height * zoom)
    }

    /// A bang the engine forwards to another config or a `Group=` selector. `*` was performed here already, so only
    /// the other running skins follow; a group includes this skin when it matches, once, in load order.
    func skin(_ skin: Skin, forward bang: Bang, toConfig config: String) {
        HostCallAudit.note(self, "forward \(bang.name)")
        guard permitsLayoutAction else { return }
        if let group = SkinSection.parseGroupSelector(config) {
            guard let directory = directoryStore?.directory else {
                return request(.forward(bang, toConfig: config, hops: currentHops, whileClosing: isClosing))
            }
            for target in directory.runtimes(inGroup: group) {
                deliver(bang.name, to: target) { .bang(bang, from: self.config, hops: $0) }
            }
            return
        }
        let name = SkinLibrary.normalizedConfigName(config)
        guard name == "*" else { return send(bang, toConfig: name) }
        guard let directory = directoryStore?.directory else {
            return request(.forward(bang, toConfig: "*", hops: currentHops, whileClosing: isClosing))
        }
        for target in directory.runtimes where target !== self {
            deliver(bang.name, to: target) { .bang(bang, from: self.config, hops: $0) }
        }
    }

    /// Window, group, config and app bangs: which kind they are is decided here (false: not supported on macOS, and the
    /// engine records a compatibility note). Window bangs change the window model and group bangs go to the group's
    /// skins from here; what the others do is done on the main thread (`SkinWindowController.apply`).
    func skin(_ skin: Skin, handle bang: Bang) -> Bool {
        handleHostBang(skin, bang: bang, completion: nil) != .unsupported
    }

    func skin(_ skin: Skin, handle bang: Bang, completion: @escaping () -> Void) -> SkinHostBangOutcome {
        handleHostBang(skin, bang: bang, completion: completion)
    }

    private func capturePreparedMenu(for bangName: String) -> SkinPreparedMenu {
        let items = skin.contextMenuItems()
        if bangName == "skinmenu" {
            return SkinPreparedMenu(
                runtimeID: ObjectIdentifier(self),
                items: items,
                name: ManageModel.metadataValue(skin.metadata, "Name"),
                weather: MacWeatherMeasure.attributionInfo(for: skin)
            )
        }
        return SkinPreparedMenu(runtimeID: ObjectIdentifier(self), items: items, name: nil, weather: (false, nil))
    }

    private func handleHostBang(_ skin: Skin, bang: Bang, completion: (() -> Void)?) -> SkinHostBangOutcome {
        HostCallAudit.note(self, "handle \(bang.name)")
        guard !isClosed else { return .handled }
        guard permitsLayoutAction else { return .handled }
        if bang.name == "setupdate" || bang.name == "forceenablevisiblemode" {
            startTimer()
            return .handled
        }
        if bang.name == "sendkey" {
            sendKey(bang)
            return .handled
        }
        if bang.name == "resetstats" {
            skin.sideEffects.perform(.hostBang("!ResetStats")) {
                skin.system.resetNetworkStatistics()
            }
            return .handled
        }
        guard let kind = HostBangs.kind(of: bang.name) else { return .unsupported }
        switch kind {
        case .window:
            windowBang(bang)
            return .handled
        case .group:
            groupBang(bang)
            return .handled
        case .lifecycle, .ui, .system:
            break
        }
        let isSkinMenu = bang.name == "skinmenu" || bang.name == "skincustommenu"
        let suspends = completion != nil && !isClosing
            && (isSkinMenu || bang.name == "traymenu" || bang.name == "setclip" || bang.name == "setwallpaper")
        func makeHostBang(hops: Int) -> HostBang {
            var host = HostBang(bang: HostBangs.preparedForMain(bang, of: skin), hops: hops, whileClosing: isClosing)
            if suspends, let completion {
                nextHostBangID &+= 1
                let id = nextHostBangID
                hostBangCompletions[id] = (currentHops, completion)
                host.completion = HostBangCompletion(runtime: self, id: id)
            }
            return host
        }
        var captureOwnMenu = false
        if isSkinMenu, !isClosing {
            let rawTarget = bang.args.first?.trimmingCharacters(in: .whitespaces) ?? ""
            if rawTarget.isEmpty {
                captureOwnMenu = true
            } else if rawTarget != "*", SkinSection.parseGroupSelector(rawTarget) == nil {
                let targetName = SkinLibrary.normalizedConfigName(rawTarget)
                if targetName.caseInsensitiveCompare(config) == .orderedSame {
                    captureOwnMenu = !isRetiredForLayout
                } else if let state = directorySnapshot(for: targetName), !state.loadPending,
                          let target = state.directory.runtime(for: targetName), !target.isRetiredForLayout {
                    let delivered = deliver(bang.name, to: target) { .prepareMenu(makeHostBang(hops: $0)) }
                    return delivered && suspends ? .suspended : .handled
                }
            }
        }
        var host = makeHostBang(hops: currentHops)
        if captureOwnMenu { host.preparedMenu = capturePreparedMenu(for: bang.name) }
        switch kind {
        case .lifecycle: request(.lifecycle(host))
        case .ui: request(.ui(host))
        default: request(.system(host))
        }
        return suspends ? .suspended : .handled
    }

    /// Media-key commands run with the skin, so its side effects, permissions and issues stay on its executor.
    private func sendKey(_ bang: Bang) {
        guard bang.args.count == 1, let key = MediaKeyCommand(sendKey: bang.args[0]) else {
            skin.log("!SendKey: unknown key \"\(bang.args.first ?? "")\"", level: .warning)
            return
        }
        MediaKeySender.perform(key, skin: skin, center: .current, live: true, permissionChanged: { trusted in
            if self.notedSendKeyAccessibility && trusted {
                self.notedSendKeyAccessibility = false
                self.skin.removeIssue(MediaKeyMeasure.accessibilityNote)
            }
        }, missingAccessibility: {
            self.notedSendKeyAccessibility = true
            self.skin.addIssue(MediaKeyMeasure.accessibilityNote)
        })
    }

    /// Lua `SKIN:FadeWindow`: the saved AlphaValue stays; the window model notes what it was faded to.
    func skin(_ skin: Skin, fadeWindowFrom from: Int, to: Int) -> Bool {
        HostCallAudit.note(self, "fadeWindow")
        guard !isRetiredForLayout else { return true }
        model.settings.fadedAlpha = SkinFadedAlpha(value: min(max(to, 0), 255), base: model.settings.alphaValue)
        request(.fadeWindow(from: from, to: to))
        return true
    }

    /// The needs travel in the snapshot, published when the work ends (`.snapshotChanged(.outsidePointerNeeds)`).
    func skinOutsidePointerNeedsChanged(_ skin: Skin) {}

    func skin(_ skin: Skin, mouseCaptureRequest: MouseCaptureRequest?) {
        HostCallAudit.note(self, "mouseCapture")
        guard !isRetiredForLayout else { return }
        request(.mouseCapture(mouseCaptureRequest))
    }

    func skinWillBeginWork(_ skin: Skin) {
        HostCallAudit.note(self, "skinWillBeginWork")
        workActivity?.begin()
    }

    func skinDidFinishWork(_ skin: Skin) {
        defer { workActivity?.end() }
        HostCallAudit.note(self, "skinDidFinishWork")
        publishSnapshot()
        syncTextEditCaretTimer()
    }

    /// MacGlass: the glass views follow the engine's regions (asked right before the redraw that shows the new layout).
    func skinGlassRegionsChanged(_ skin: Skin, regions: [GlassRegion]) {
        HostCallAudit.note(self, "skinGlassRegionsChanged")
        guard !isClosed else { return }
        request(.glass(regions))
    }

    /// From the window's facts. Debug builds compare with the live window while the skin runs on the main executor.
    func skinWindowTakesPointer(_ skin: Skin) -> Bool {
        HostCallAudit.note(self, "skinWindowTakesPointer")
        let answer = model.takesPointer
        #if DEBUG
        if SnapshotAudit.isActive(self), let live = window?.liveTakesPointer {
            SnapshotAudit.compare("takes the pointer", self, snapshot: answer, live: live, sides: SkinRuntime.auditSides)
        }
        #endif
        return answer
    }

    /// How the debug comparison names the two answers it compares.
    static let auditSides = (predicted: "the window model", live: "the window")

    func skin(_ skin: Skin, execute target: String, arguments: [String]) {
        HostCallAudit.note(self, "execute")
        guard !isRetiredForLayout || (isClosing && acceptsLayoutCloseActions) else { return }
        switch SkinRuntime.executePlan(skin, target: target, arguments: arguments) {
        case .nothing:
            break
        case .unsupported(let t):
            Log.write("Cannot run \"\(t)\" (Windows programs are not supported)", level: .warning, source: config)
        case let plan:
            request(.open(plan, whileClosing: isClosing))
        }
    }

    /// Extensions of Windows programs, scripts and shortcuts that skins run with `["…"]`; none of them opens on a Mac.
    static let windowsProgramExtensions: Set<String> = ["exe", "com", "bat", "cmd", "scr", "pif", "msi", "vbs", "vbe",
                                                         "js", "jse", "wsf", "wsh", "ps1", "lnk", "ahk"]

    /// What `[target arguments…]` does: a URL opens; an application bundle opens the arguments that are files
    /// (relative to the skin folder) or URLs — the way skins open files in `#CONFIGEDITOR#` — and other arguments
    /// (command-line switches) are dropped; any other existing file opens with its default app; a Windows program
    /// or script is logged as not supported, even when the file exists.
    static func executePlan(_ skin: Skin, target: String, arguments: [String]) -> SkinExecutePlan {
        let t = target.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return .nothing }
        if let url = URL(string: t), let scheme = url.scheme, scheme.count > 1 { return .open(url) }
        let path = skin.absolutePath(t)
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) else { return .unsupported(t) }
        let url = URL(fileURLWithPath: path)
        // A Windows program or script that ships with a skin (`["#CURRENTPATH#Tool.exe"]`): opening it would only make
        // Finder say that macOS cannot open Windows applications, so it is logged instead.
        if !isFolder.boolValue, windowsProgramExtensions.contains(url.pathExtension.lowercased()) { return .unsupported(t) }
        if isFolder.boolValue, url.pathExtension.caseInsensitiveCompare("app") == .orderedSame {
            let files = arguments.prefix(32).compactMap { raw -> URL? in
                let a = raw.trimmingCharacters(in: .whitespaces)
                guard !a.isEmpty else { return nil }
                if let url = URL(string: a), let scheme = url.scheme, scheme.count > 1 { return url }
                let p = skin.absolutePath(a)
                return FileManager.default.fileExists(atPath: p) ? URL(fileURLWithPath: p) : nil
            }
            if !files.isEmpty { return .openFiles(files, app: url) }
        }
        return .open(url)
    }

    func skin(_ skin: Skin, log message: String, level: SkinLogLevel) {
        HostCallAudit.note(self, "log \(message.prefix(80))")
        Log.write(message, level: level, source: config)
    }

    func textSize(_ text: String, style: TextStyle, wrapWidth: Double?, for skin: Skin) -> (width: Double, height: Double) {
        HostCallAudit.note(self, "textSize")
        return SkinRenderer.textSize(text, style: style, wrapWidth: wrapWidth, for: skin)
    }

    func textEditLayout(_ text: String, style: TextStyle, viewport: SkinRect, multiline: Bool,
                        for skin: Skin) -> TextEditLayout {
        HostCallAudit.note(self, "textEditLayout")
        return SkinRenderer.textEditLayout(text, style: style, viewport: viewport, multiline: multiline, for: skin)
    }

    func imageSize(atPath path: String) -> (width: Double, height: Double)? {
        HostCallAudit.note(self, "imageSize")
        return Images.size(atPath: path)
    }

    private var isSkinVisible: Bool {
        !model.settings.hidden
            && !(model.facts?.isScreenLocked ?? false)
            && !(model.facts?.isOccluded ?? false)
    }

    /// The environment store's screens, paths and appearance with the window model's place, Z position and screen
    /// (AutoSelectScreen). Debug builds compare it with the live window's while the skin runs on the main executor.
    func environment(for skin: Skin) -> SkinEnvironment {
        HostCallAudit.note(self, "environment")
        let settings = model.settings
        var env = EnvironmentStore.shared.environment(windowFrame: model.frame, zPosition: settings.zPosition,
                                                      autoSelectScreen: settings.autoSelectScreen,
                                                      visible: isSkinVisible, zoomFactor: settings.zoomFactor)
        env.defaultZoomFactor = Double(settings.defaultZoomPercent) / 100
        env.forceDefaultZoom = settings.forceDefaultZoom
        #if DEBUG
        if SnapshotAudit.isActive(self), let live = window?.liveEnvironment(for: skin) {
            SnapshotAudit.compare("environment", self, snapshot: env, live: live, sides: SkinRuntime.auditSides)
        }
        #endif
        return env
    }

    // MARK: SkinImageQueries

    // Not audited (`HostCallAudit`): they read only `Images`, which any thread may, and nothing of the runtime. The
    // snapshot's hit map asks them from the main thread (a Button's pixels under the pointer).

    func imageExifOrientation(atPath path: String) -> Int {
        Images.exifOrientation(atPath: path)
    }

    func imagePixelAlpha(atPath path: String, x: Int, y: Int, exifOriented: Bool) -> Double? {
        Images.pixelAlpha(atPath: path, x: x, y: y, oriented: exifOriented)
    }
}

/// What `[target arguments…]` does (`SkinRuntime.executePlan`).
enum SkinExecutePlan: Equatable {
    case nothing
    /// A URL (`https://…`) or a file / app to open with its default handler.
    case open(URL)
    /// Files given as arguments to an application: `["#CONFIGEDITOR#" "#CURRENTPATH#Settings.inc"]`.
    case openFiles([URL], app: URL)
    case unsupported(String)
}

extension SkinRuntime: SkinCompanionChannel {
    /// On the skin's executor: asked of the main thread in order with the skin's other requests.
    func companion(_ companion: SkinCompanionRequest) {
        HostCallAudit.note(self, "companion")
        request(.companion(companion))
    }

    /// Opens an InputText box over the skin's window; `answered` runs here, on the skin's executor, with what the
    /// person typed (nil: dismissed), unless the box is cancelled or the skin closes first. On the executor.
    func showInputText(_ settings: InputTextSettings, answered: @escaping (String?) -> Void) -> Int {
        HostCallAudit.note(self, "showInputText")
        lastCompanionID += 1
        let id = lastCompanionID
        inputTextAnswers[id] = answered
        let size = CGSize(width: skin.width.isFinite ? skin.width : 0, height: skin.height.isFinite ? skin.height : 0)
        request(.companion(.showInputText(id: id, settings: settings, skinSize: size,
                                         zoomFactor: skin.effectiveZoomFactor)))
        return id
    }

    /// Closes the box `id` without an answer. On the executor.
    func cancelInputText(_ id: Int) {
        HostCallAudit.note(self, "cancelInputText")
        guard inputTextAnswers.removeValue(forKey: id) != nil else { return }
        request(.companion(.cancelInputText(id: id)))
    }

    /// Follows the window's moves: `settled` runs here, on the skin's executor, once they stopped, until the watch ends
    /// or the skin closes. On the executor.
    func followWindowMoves(settled: @escaping () -> Void) -> Int {
        HostCallAudit.note(self, "followWindowMoves")
        lastCompanionID += 1
        let id = lastCompanionID
        windowFollowers[id] = settled
        request(.companion(.followWindow(id: id)))
        return id
    }

    /// Ends the watch `id`. On the executor.
    func stopFollowingWindow(_ id: Int) {
        HostCallAudit.note(self, "stopFollowingWindow")
        guard windowFollowers.removeValue(forKey: id) != nil else { return }
        request(.companion(.stopFollowingWindow(id: id)))
    }
}

/// Calls the engine makes to a runtime (its `SkinHost` and companion channel) must come from the skin's executor, as
/// the engine promises its host: a plugin's background work that logs, redraws or runs an action without handing it to
/// the skin's executor first would reach the runtime from another thread, where it races the skin's own work once the
/// skin leaves the main thread. Debug builds note such calls; the self-tests fail the suite in which one was made
/// (`drain`). Exclusive access counts as the owner's (`executor.isCurrent`). The image queries are not audited: any
/// thread may ask them.
enum HostCallAudit {
    private static let stray = Guarded<[String]>([])

    /// Notes `call` when it does not come from `runtime`'s executor. Debug builds only.
    @inline(__always)
    static func note(_ runtime: SkinRuntime, _ call: @autoclosure () -> String) {
        #if DEBUG
        guard let skin = runtime.skin, !skin.executor.isCurrent else { return }
        let thread = Thread.isMainThread ? "the main thread" : (Thread.current.name.flatMap { $0.isEmpty ? nil : $0 }
                                                                 ?? "another thread")
        let note = "\(runtime.config): \(call()) on \(thread)"
        stray.access { if $0.count < 100 { $0.append(note) } }
        #endif
    }

    /// The calls noted since the last drain, and forgets them.
    static func drain() -> [String] {
        stray.access { calls in
            defer { calls = [] }
            return calls
        }
    }
}
