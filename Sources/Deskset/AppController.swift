import AppKit
import DesksetCore
import DesksetRender

/// App delegate: menu bar item, skin lifecycle, state, Manage window, skin installation, system events.
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let state: AppState
    let skinsDirectory: URL
    let layoutsDirectory: URL
    let backupsDirectory: URL
    /// The bundled default skins (`DefaultSkins`, see `DefaultSkins`); nil when the app has none.
    let defaultSkinsSource: URL?
    /// `#SETTINGSPATH#`: where `Stationery.inc` is kept.
    let settingsDirectory: URL
    let layoutWallpaper: LayoutWallpaper
    /// The system data shared by every desktop skin and the app's statistics controls.
    let system: SystemDataSource
    lazy var layoutStore = LayoutStore(directory: layoutsDirectory)
    lazy var layouts = LayoutController(app: self)
    /// Invalidates deferred lifecycle requests made by the desktop a layout replaces.
    var lifecycleGeneration = 0
    /// False for headless use (`--self-test`, `--snapshot-ui`): skin windows are created but never shown.
    let presentsWindows: Bool
    /// The widget on the desktop follows the Studio a moment later (`EditingSession`): a step's reload waits for the
    /// next turn of the run loop, after the canvas drew the step, and a gesture's previews reach it at most about 20
    /// times a second. Headless it follows at once, unless a self-test asks.
    var defersDesktopUpdates: Bool

    /// Running skins keyed by lowercased config name. The skins' directory follows every change.
    private(set) var controllers: [String: SkinWindowController] = [:] {
        didSet { if directoryHeld == 0 { publishDirectory() } }
    }
    /// While positive, a change of `controllers` is not published yet (`activate` publishes once, when it is done).
    private var directoryHeld = 0
    /// What the skins know of each other: the running ones and the configs a bang is loading (`SkinDirectory`).
    let skinDirectory = SkinDirectoryStore()
    /// Where the desktop skins run (the `SkinThreading` default, read once at launch; `.main` for the self-tests and
    /// every headless mode).
    let threading: SkinThreading
    /// Production uses the shared live monitor; bounded stress fixtures can supply their own diagnostic clock.
    let workWatchdog: SkinWorkWatchdog
    /// The engine thread every desktop skin shares with `SkinThreading=engine` (docs/skin-threading.md §15, phase 2):
    /// made with the first skin it runs. nil with `.main`, and before then.
    private(set) var engineThread: SkinThreadExecutor?
    /// The bounded workers used by the pool mode, created with its first skin.
    private(set) var skinThreadPool: SkinThreadPool?
    /// Where a config's skin runs: the engine thread, a stable pool worker or the main executor. Self-tests put
    /// some skins on threads of their own. The Studio's own instance of a widget, the Manage window's dry runs and
    /// thumbnails are not desktop skins: they always run on the main executor (§8.5, §8.7).
    lazy var skinExecutor: (String) -> SkinExecutor = { [unowned self] config in
        switch self.threading {
        case .main: return MainSkinExecutor.shared
        case .engine: return self.sharedEngineThread()
        case .pool:
            if self.skinThreadPool == nil { self.skinThreadPool = SkinThreadPool() }
            return self.skinThreadPool!.executor(for: SkinLibrary.normalizedConfigName(config).lowercased())
        }
    }
    /// Last position of each config in this session (used on refresh when SavePosition is off).
    var sessionPositions: [String: (Double, Double)] = [:]
    private var statusItem: NSStatusItem?
    private let statusMenu = NSMenu()
    private(set) lazy var menuBarPanel = MenuBarPanelController(app: self)
    private var pendingOpenURLs: [URL] = []
    private var launched = false
    private var cachedLibrary: [SkinConfig]?
    private var lastMissRescan: TimeInterval = -.infinity
    private(set) var manageWindow: ManageWindowController?
    /// The editing sessions of the widgets the Studio has edited, by lowercased config: a widget's undo stack belongs to
    /// the app, not to the Studio window, and lasts until the app quits.
    private(set) var studioSessions: [String: EditingSession] = [:]
    /// Text files the built-in code editor has open outside the skin editor (`showCodeFile`).
    private(set) var codeFileWindows: [CodeFileWindowController] = []
    /// Folder and documentation links opened by the context menus; replaceable without changing other file actions.
    var openMenuURL: (URL) -> Void = { _ = NSWorkspace.shared.open($0) }
    /// The window `bringToFront` last brought up (also headless, for self-tests).
    weak var lastBroughtToFront: NSWindow?
    private(set) lazy var installer = SkinInstallFlow(app: self)
    /// Watches the mouse outside the skin windows while a skin asks for it (Plugin=Slider sees clicks anywhere).
    private(set) lazy var outsidePointer = OutsidePointerMonitor(app: self)
    /// Full-desktop capture overlay for `!Mouse:StartCapture` / `!Mouse:StopCapture`.
    private(set) lazy var mouseCapture = MouseCaptureController(app: self)
    /// Ctrl–Option selection and the selected skins' shared move / zoom gesture.
    private(set) lazy var skinSelection = SkinSelectionController(app: self)
    private(set) lazy var skinToolTips = SkinToolTipPresenter(app: self)
    private(set) lazy var clickThroughOverride = ClickThroughOverride(app: self)
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var fileLoggingObserver: NSObjectProtocol?
    private var uiThemeObserver: NSObjectProtocol?
    /// Only the primary desktop instance configures and stops the persistent statistics service.
    private var networkStatisticsOwner: SystemMonitor?
    private var startupCrashWatcher: StartupCrashWatcher?
    private var safeStartController: SafeStartController?
    private(set) var startupRecoveryAborted = false
    /// The fonts generation the running skins were last laid out again for (`fontsChanged`). Fonts announces every
    /// change a turn later (`Fonts.didChangeNotification`); a change a caller already passed on is not passed on twice.
    private var fontsGenerationSeen = Fonts.generation
    /// The appearance the running skins last saw (`appearanceChanged`); nil until the app observes it.
    private var appearanceSeen: SkinAppearance?
    private var appearanceObservation: NSKeyValueObservation?
    /// Watches the preference keys behind the clock, week and temperature settings (`regionalSettingsChanged`).
    private var regionalDefaults: RegionalDefaultsObserver?
    private var regionalRecheck: DispatchWorkItem?
    private var updateAlertVisible = false
    private var updateFlowStorage: AppUpdateFlow?
    private var updateHandoff: AppUpdateInstaller.Handoff?
    private(set) var terminationDecisionInProgress = false
    private final class RestartRequest {
        var completion: ((Bool) -> Void)?
        var handoff: AppRestart.Handoff?
        var didPrepare = false
        var committed = false
        init(completion: @escaping (Bool) -> Void) { self.completion = completion }
        func finish(_ success: Bool) {
            let answer = completion
            completion = nil
            answer?(success)
        }
    }
    private var restartRequest: RestartRequest?
    /// The existing background preparation and native termination paths are replaceable in headless tests.
    var prepareRestart: (URL, @escaping (Result<AppRestart.Handoff, Error>) -> Void) -> Void = { url, answer in
        DispatchQueue.global(qos: .userInitiated).async { answer(Result { try AppRestart.prepare(appURL: url) }) }
    }
    var terminateForRestart: () -> Void = { NSApp.terminate(nil) }
    var updateFlow: AppUpdateFlow {
        if let updateFlowStorage { return updateFlowStorage }
        let flow = AppUpdateFlow(presentsWindows: presentsWindows) { [weak self] prepared in
            self?.prepareUpdateInstallation(prepared)
        }
        flow.onCancelVersion = { [weak self] release in
            self?.updates.skipUpdate(release)
        }
        AppTheme.register(flow.window, app: self)
        updateFlowStorage = flow
        return flow
    }
    lazy var updates: AppUpdateController = {
        let controller = AppUpdateController(state: state)
        controller.onNotice = { [weak self] notice, automatic in
            self?.showUpdateNotice(notice, automatic: automatic) ?? false
        }
        controller.onChange = { [weak self] in self?.updateUpdateIndicator() }
        return controller
    }()

    private var systemAsleep = false
    private var screensAsleep = false
    private var sessionInactive = false
    private var updatesPaused: Bool { systemAsleep || screensAsleep || sessionInactive }
    var isSessionOrScreenLocked: Bool { screensAsleep || sessionInactive }

    /// The config the Manage window shows on a first launch (the first one the first-run layout loaded).
    private(set) var firstRunSelection = DefaultSkins.firstClock.config

    init(state: AppState? = nil, skinsDirectory: URL = Paths.skins, layoutsDirectory: URL = Paths.layouts,
         backupsDirectory: URL = Paths.backups, defaultSkinsSource: URL? = Paths.defaultSkins,
         settingsDirectory: URL = Paths.appSupport, presentsWindows: Bool = true, threading: SkinThreading = .main,
         workWatchdog: SkinWorkWatchdog = .shared, layoutWallpaper: LayoutWallpaper? = nil,
         system: SystemDataSource = SystemMonitor.shared, updateFlow: AppUpdateFlow? = nil) {
        self.threading = threading
        self.workWatchdog = workWatchdog
        self.system = system
        self.state = state ?? AppState()
        self.skinsDirectory = skinsDirectory
        self.layoutsDirectory = layoutsDirectory
        self.backupsDirectory = backupsDirectory
        self.defaultSkinsSource = defaultSkinsSource
        self.settingsDirectory = settingsDirectory
        self.layoutWallpaper = layoutWallpaper ?? (presentsWindows
            ? SystemLayoutWallpaper(file: settingsDirectory.appendingPathComponent("Wallpaper.bmp"))
            : MemoryLayoutWallpaper())
        self.presentsWindows = presentsWindows
        self.updateFlowStorage = updateFlow
        defersDesktopUpdates = presentsWindows
        super.init()
        uiThemeObserver = observeState(.desksetUIThemeChanged) { app in
            AppTheme.applyAll(for: app)
        }
        if let window = self.updateFlowStorage?.window {
            AppTheme.register(window, app: self)
        }
        self.updateFlowStorage?.onCancelVersion = { [weak self] release in
            self?.updates.skipUpdate(release)
        }
    }

    deinit {
        if let fileLoggingObserver { NotificationCenter.default.removeObserver(fileLoggingObserver) }
        if let uiThemeObserver { NotificationCenter.default.removeObserver(uiThemeObserver) }
    }

    private func observeState(_ name: Notification.Name,
                              _ action: @escaping (AppController) -> Void) -> NSObjectProtocol {
        NotificationCenter.default.addObserver(forName: name, object: state, queue: .main) { [weak self] _ in
            guard let self else { return }
            action(self)
        }
    }

    /// The engine thread, made the first time a skin needs it. Main thread.
    private func sharedEngineThread() -> SkinThreadExecutor {
        if let engineThread { return engineThread }
        let thread = SkinThreadExecutor(name: "Deskset skin engine", qualityOfService: .userInitiated)
        engineThread = thread
        return thread
    }

    /// Ends the skin threads once the work queued on them has run (the skins must have closed: self-tests, after
    /// `stopAllForTermination`). A later skin gets new workers.
    func endEngineThread() {
        engineThread?.stop()
        engineThread = nil
        skinThreadPool?.stop()
        skinThreadPool = nil
    }

    /// Said in the log at launch about the `SkinThreading` default (an unknown value; the main thread).
    var threadingNote: String?
    var initialLayoutCommand: LayoutCommand?
    var layoutCommandServer: LayoutCommandServer?
    var layoutCommandsReady = false
    var pendingLayoutCommands: [(LayoutCommandRequest, (Bool) -> Void)] = []

    // MARK: Lifecycle

    /// Applied only once this process owns the desktop; constructing an app fixture must not change the logger.
    func applyFileLoggingPreference() {
        guard !isTerminating else { return }
        if fileLoggingObserver == nil {
            fileLoggingObserver = observeState(.desksetGlobalSettingsChanged) { app in
                app.applyFileLoggingPreference()
            }
        }
        Log.fileLoggingEnabled = state.fileLoggingEnabled
        Log.rotateIfNeeded()
        DebugWindowController.window(for: self)?.refreshLogFileMenu()
    }

    func setFileLoggingEnabled(_ enabled: Bool) {
        state.setFileLoggingEnabled(enabled)
        state.saveNow()
        applyFileLoggingPreference()
    }

    /// Deletion stops logging even when closing or removing the file fails.
    func deleteLogFile(removeFile: ((URL) throws -> Void)? = nil) throws {
        state.setFileLoggingEnabled(false)
        state.saveNow()
        defer { DebugWindowController.window(for: self)?.refreshLogFileMenu() }
        if let removeFile { try Log.deleteFile(removeFile: removeFile) }
        else { try Log.deleteFile() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if presentsWindows, AppInstallation.handleLaunchIfNeeded() {
            isDuplicateInstance = true // This installer instance must never save a stale copy of state.json.
            return
        }
        if handOffToRunningInstance() { return }
        if presentsWindows {
            let lockURL = settingsDirectory.appendingPathComponent(".layout-command.lock")
            do {
                guard let lock = try LayoutInstanceLock.acquire(at: lockURL) else {
                    // A launch may have its lock before its listener is ready. Never start another desktop on timeout.
                    isDuplicateInstance = true
                    let request = initialLayoutCommand.map(LayoutCommandRequest.command) ?? .reopen(pendingOpenURLs)
                    let client = LayoutCommandClient()
                    let target = client.discover(timeout: 2) ?? LayoutInstanceLock.owner(at: lockURL)
                    let result = target.map { client.send(request, to: $0) }
                        ?? .failed("Another Deskset instance is starting but has not published its process identifier.")
                    if initialLayoutCommand != nil, !pendingOpenURLs.isEmpty, let target {
                        _ = client.send(.reopen(pendingOpenURLs), to: target)
                    }
                    if case .failed(let message) = result {
                        fputs("Deskset: \(message)\n", stderr)
                        exit(1)
                    }
                    NSApp.terminate(nil)
                    return
                }
                layoutCommandServer = LayoutCommandServer(instanceLock: lock) { [weak self] request, completion in
                    guard let self else { completion(false); return }
                    self.receiveLayoutCommand(request, completion: completion)
                }
            } catch {
                isDuplicateInstance = true
                fputs("Deskset: Could not acquire the application instance lock: \(error.localizedDescription)\n", stderr)
                exit(1)
            }
        }
        if presentsWindows { applyFileLoggingPreference() }
        Paths.ensureDirectories()
        if presentsWindows, layoutCommandServer != nil, let monitor = system as? SystemMonitor {
            monitor.configureNetworkStatistics(fileURL: settingsDirectory.appendingPathComponent("network-statistics.json"))
            networkStatisticsOwner = monitor
        }
        Log.write("Deskset \(DesksetCore.version) starting on macOS "
                  + ProcessInfo.processInfo.operatingSystemVersionString
                  + "; legacy ANSI skins use code page \(TextDecoding.ansiCodePage)")
        if let threadingNote {
            Log.write(threadingNote, level: .warning)
        } else if threading == .engine {
            Log.write("Desktop skins run on the engine thread")
        } else if threading == .pool {
            Log.write("Desktop skins share \(SkinThreadPool.defaultWorkerCount) skin worker threads")
        }
        // `defaults write app.deskset.Deskset MainThreadStallLog -int 50`: main-thread stalls go to the log.
        MainThreadStallMonitor.shared.configure(from: .standard)
        // `defaults write app.deskset.Deskset FrameTimingLog -int 10`: how evenly each skin's frames come, in the log.
        FrameTimingLog.configure(from: .standard)
        if !Paths.isAppBundle { NSApp.applicationIconImage = AppIcon.image(size: 512) }
        guard presentsWindows, layoutCommandServer != nil else {
            continueLaunching(safeStart: false)
            return
        }
        let watcher = StartupCrashWatcher(settingsDirectory: settingsDirectory,
                                          executableURL: Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0]))
        startupCrashWatcher = watcher
        let controller = SafeStartController()
        safeStartController = controller
        controller.begin(loadCrashCount: { [weak self] deliver in
            watcher.begin { [weak self] summary in
                guard let self, !self.isTerminating, !self.startupRecoveryAborted else { return }
                if let warning = summary.warning { Log.write(warning, level: .warning) }
                deliver(summary.recentCrashCount)
            }
        }, completion: { [weak self] restore in
            guard let self, !self.isTerminating, !self.startupRecoveryAborted else { return }
            self.safeStartController = nil
            do {
                if restore { try self.prepareSafeStartRecovery() }
                self.continueLaunching(safeStart: restore)
            } catch {
                self.abortStartupRecovery()
                Log.write("Safe Start could not save the startup layout: \(error.localizedDescription)", level: .error)
                let alert = NSAlert()
                alert.icon = AppIcon.image(size: 64)
                alert.messageText = L("Could not start with the default layout")
                alert.informativeText = error.localizedDescription
                alert.addButton(withTitle: L("OK"))
                _ = alert.runModal()
                self.quitAction()
            }
        })
    }

    /// Continues only after the primary instance has finished offering startup recovery.
    private func continueLaunching(safeStart: Bool) {
        guard !isTerminating, !startupRecoveryAborted else { return }
        NSApp.mainMenu = MainMenu.make(app: self)
        CodeEditorRouter.install(app: self)
        WebParserAccess.install(settingsFolder: Paths.appSupport)
        // Weather skins may reach MET Norway from here on (never in the command-line modes or the self-tests).
        WeatherWiring.install()
        let firstRun = state.data.skins.isEmpty && !state.data.hasLoadedLayout
        installDefaultSkinsIfNeeded()
        ensureStationeryFile()
        setUpStatusItem()
        observeSystem()
        observeFonts()
        // What SysColor and Chameleon ask AppKit, and the screens, paths and appearance every skin reads, published for
        // skins that update on threads of their own.
        DesktopInputs.publishAll()
        EnvironmentStore.shared.publish()
        observeAppearance()
        let opensFiles = !pendingOpenURLs.isEmpty
        let finishedLoading: () -> Void = { [weak self] in
            // First launch: show where things are (the menu bar icon can be hidden by macOS), beside the first widgets
            // rather than over them, once they are placed.
            guard let self else { return }
            if self.initialLayoutCommand == .manageLayouts {
                self.showManageWindow(selecting: nil, file: nil, tab: .layouts)
            } else if case .about(let tab) = self.initialLayoutCommand {
                self.showAbout(tab: tab)
            } else if case .debug(let tab, let config) = self.initialLayoutCommand {
                self.showDebug(tab: tab, config: config)
            } else if self.initialLayoutCommand == nil, firstRun, !opensFiles {
                let manage = self.manageWindow ?? ManageWindowController(app: self)
                self.manageWindow = manage
                manage.placeBeside(self.controllers.values.map { $0.window.frame })
                self.showManageWindow(selecting: self.firstRunSelection, file: nil)
            }
            self.finishLayoutCommandStartup()
        }
        if safeStart {
            // An accepted recovery takes precedence over a layout supplied at launch.
            loadSafeStartLayout(then: finishedLoading)
        } else if case .loadLayout(let name) = initialLayoutCommand {
            // A valid layout is the first desktop: do not briefly load first-run or previous-session skins first.
            loadLayout(named: name) { [weak self] success in
                guard let self else { return }
                if success { finishedLoading() }
                else {
                    fputs("Deskset: Could not load layout \"\(name)\"; restoring the previous desktop.\n", stderr)
                    self.loadActiveSkins(then: finishedLoading)
                }
            }
        } else {
            loadActiveSkins(then: finishedLoading)
        }
        launched = true
        if opensFiles {
            installer.open(CodeEditorRouter.routeOpenedFiles(pendingOpenURLs, app: self))
            pendingOpenURLs = []
        }
        if presentsWindows { updates.start() }
    }

    /// A failed recovery must neither load the old desktop nor write a stale state during termination.
    func abortStartupRecovery() {
        guard !startupRecoveryAborted else { return }
        startupRecoveryAborted = true
        isTerminating = true
        safeStartController?.cancel()
        safeStartController = nil
        layoutCommandsReady = false
        let pending = pendingLayoutCommands
        pendingLayoutCommands.removeAll()
        layoutCommandServer?.stop()
        layoutCommandServer = nil
        for (_, completion) in pending { completion(false) }
    }

    /// Set when this launch handed over to an instance that was already running (see `handOffToRunningInstance`).
    private var isDuplicateInstance = false

    /// Another copy of Deskset (same bundle identifier: say one in Downloads and one in Applications, or a build next
    /// to the installed app) is already running. Two instances would draw every skin twice and overwrite each
    /// other's state.json, so the running one is asked to show its Manage window (or to install the packages, ZIP
    /// archives or folders this launch was opened with) and this one quits. Of two copies started at the same
    /// moment, the one launched first (then the lower process id) stays.
    private func handOffToRunningInstance() -> Bool {
        guard presentsWindows, Paths.isAppBundle, let id = Bundle.main.bundleIdentifier else { return false }
        let me = NSRunningApplication.current
        func startedEarlier(_ other: NSRunningApplication) -> Bool {
            if let a = other.launchDate, let b = me.launchDate, a != b { return a < b }
            return other.processIdentifier < me.processIdentifier
        }
        guard let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: {
                  $0.processIdentifier != me.processIdentifier && !$0.isTerminated && startedEarlier($0)
                    && !($0.bundleURL.map(AppInstallation.isInstallationSource) ?? false)
                    && !($0.bundleURL.map(AppUpdateInstaller.isHelperApplication) ?? false)
              }),
              let otherURL = other.bundleURL else { return false }
        isDuplicateInstance = true
        Log.write("Deskset is already running (pid \(other.processIdentifier)); handing over and quitting")
        if let initialLayoutCommand {
            let result = LayoutCommandClient().send(.command(initialLayoutCommand), to: other.processIdentifier)
            let status: Int32
            if case .failed(let message) = result {
                fputs("Deskset: \(message)\n", stderr)
                status = 1
            } else { status = 0 }
            if !pendingOpenURLs.isEmpty {
                // Preserve files Finder supplied as well as the explicit command.
                let configuration = NSWorkspace.OpenConfiguration()
                NSWorkspace.shared.open(pendingOpenURLs, withApplicationAt: otherURL, configuration: configuration) { _, _ in
                    DispatchQueue.main.async { exit(status) }
                }
            } else { exit(status) }
            return true
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        let quit: (NSRunningApplication?, Error?) -> Void = { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
        if pendingOpenURLs.isEmpty {
            NSWorkspace.shared.openApplication(at: otherURL, configuration: configuration, completionHandler: quit)
        } else {
            NSWorkspace.shared.open(pendingOpenURLs, withApplicationAt: otherURL, configuration: configuration,
                                    completionHandler: quit)
        }
        return true
    }

    /// Quitting with code typed in the skin editor asks first, like closing its window: it is committed, and when that
    /// fails, Save / Discard / Cancel (Cancel keeps the app running).
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !isDuplicateInstance else { return .terminateNow }
        // A nested quit inside a save/conflict modal must not authorize or cancel its outer handoff.
        guard !terminationDecisionInProgress else { return .terminateCancel }
        terminationDecisionInProgress = true
        defer { terminationDecisionInProgress = false }
        if restartRequest?.handoff == nil { cancelRestart() }
        if let studio = StudioWindowController.window(for: self), !studio.canTerminate() {
            cancelUpdateTermination()
            cancelRestart()
            return .terminateCancel
        }
        for window in codeFileWindows where !window.canTerminate() {
            cancelUpdateTermination()
            cancelRestart()
            return .terminateCancel
        }
        // Authorize only after every editor has accepted quitting. The helper still waits for this process to exit,
        // including applicationWillTerminate's state saving, before it replaces the bundle.
        do {
            try updateHandoff?.commit()
            if let request = restartRequest, let handoff = request.handoff {
                try handoff.commit()
                request.committed = true
                request.finish(true)
            }
        }
        catch {
            cancelUpdateTermination(error.localizedDescription)
            cancelRestart(error.localizedDescription)
            return .terminateCancel
        }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        safeStartController?.cancel()
        safeStartController = nil
        // A duplicate instance never loaded anything; saving its copy of the state would overwrite the running one's.
        guard !isDuplicateInstance, !startupRecoveryAborted else { return }
        if restartRequest?.committed != true { cancelRestart() }
        updates.stop()
        updateFlowStorage?.cancelAndCleanUp()
        stopAllForTermination()
        if let owner = networkStatisticsOwner {
            networkStatisticsOwner = nil
            owner.saveNetworkStatisticsAndStop()
        }
        SoundPlayer.stop()
        state.saveNow()
        Fonts.removePrivateCopies()
    }

    func prepareUpdateInstallation(_ prepared: AppPreparedUpdate) {
        guard updateHandoff == nil, restartRequest == nil, !terminationDecisionInProgress, !isTerminating,
              let version = updateFlowStorage?.release?.version.description else {
            if !isTerminating, updateFlowStorage?.phase == .preparing {
                updateFlowStorage?.installationCancelled(L("Installation was paused while Deskset was quitting or restarting."))
            }
            return
        }
        let destination = Bundle.main.bundleURL
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result {
                try AppUpdateInstaller.prepare(source: prepared.appURL, destination: destination, expectedVersion: version)
            }
            DispatchQueue.main.async {
                guard let self, self.updateFlowStorage?.phase == .preparing, !self.isTerminating,
                      !self.terminationDecisionInProgress, self.restartRequest == nil else {
                    if case .success(let handoff) = result { handoff.cancel() }
                    if let self, !self.isTerminating, self.updateFlowStorage?.phase == .preparing {
                        self.updateFlowStorage?.installationCancelled(L("Installation was paused while Deskset was quitting or restarting."))
                    }
                    return
                }
                switch result {
                case .failure(let error): self.updateFlowStorage?.installationCancelled(error.localizedDescription)
                case .success(let handoff):
                    self.updateHandoff = handoff
                    NSApp.terminate(nil)
                    // All existing termination delegates are synchronous. A return means a save/quit was cancelled.
                    self.cancelUpdateTermination()
                }
            }
        }
    }

    private func cancelUpdateTermination(_ message: String? = nil) {
        guard let handoff = updateHandoff else { return }
        handoff.cancel()
        updateHandoff = nil
        updateFlowStorage?.installationCancelled(message ?? L("Installation was paused because quitting was cancelled. You can try again when ready."))
    }

    /// Restarts only after the ordinary editor vetoes and the exact process's exit have completed.
    func requestRestart(completion: @escaping (Bool) -> Void = { _ in }) {
        guard !isTerminating, !terminationDecisionInProgress, !startupRecoveryAborted,
              restartRequest == nil, updateHandoff == nil, updateFlowStorage?.phase != .preparing else {
            completion(false)
            return
        }
        let request = RestartRequest(completion: completion)
        restartRequest = request
        prepareRestart(Bundle.main.bundleURL) { [weak self] result in
            let deliver = { [weak self] in
                guard let self else {
                    if case .success(let handoff) = result { handoff.cancel() }
                    request.finish(false)
                    return
                }
                self.preparedRestart(result, request: request)
            }
            if Thread.isMainThread { deliver() }
            else { DispatchQueue.main.async(execute: deliver) }
        }
    }

    private func preparedRestart(_ result: Result<AppRestart.Handoff, Error>, request: RestartRequest) {
        guard !request.didPrepare else {
            if case .success(let handoff) = result, handoff !== request.handoff { handoff.cancel() }
            return
        }
        request.didPrepare = true
        guard restartRequest === request, !isTerminating, !terminationDecisionInProgress,
              updateHandoff == nil, updateFlowStorage?.phase != .preparing else {
            if case .success(let handoff) = result { handoff.cancel() }
            if restartRequest === request { cancelRestart() }
            else { request.finish(false) }
            return
        }
        switch result {
        case .failure(let error): cancelRestart(error.localizedDescription)
        case .success(let handoff):
            request.handoff = handoff
            terminateForRestart()
            // A return without authorization means the synchronous termination delegate vetoed quitting.
            if !request.committed { cancelRestart() }
        }
    }

    private func cancelRestart(_ message: String? = nil) {
        guard let request = restartRequest else { return }
        restartRequest = nil
        request.handoff?.cancel()
        request.finish(false)
        if let message { Log.write("Could not restart Deskset: \(message)", level: .error) }
    }

    /// True once the app is quitting: skins are being closed ("OnCloseAction: … when Rainmeter is closed").
    private(set) var isTerminating = false

    /// How long quitting waits in all for the skins' OnCloseActions (on their threads).
    static let terminationBudget: TimeInterval = 2
    /// Once a pool worker cannot close in order, leave the other worker time to run its own close actions.
    static let terminationWorkerReserve: TimeInterval = 0.25

    /// Runs every skin's OnCloseAction and closes it, keeping the loaded set for the next launch: `.close` goes to each
    /// skin in reverse load order, then quitting waits for them to close, at most `terminationBudget` in all (a skin on
    /// the main executor has closed by then already). Bangs sent from an OnCloseAction while quitting cannot load,
    /// unload or refresh skins (they would load a skin nobody closes, or mark a skin unloaded for the next launch just
    /// because it was running when the app quit). Returns the skins that had not closed in time.
    @discardableResult
    func stopAllForTermination(budget: TimeInterval = AppController.terminationBudget) -> [String] {
        if let fileLoggingObserver {
            NotificationCenter.default.removeObserver(fileLoggingObserver)
            self.fileLoggingObserver = nil
        }
        if let uiThemeObserver {
            NotificationCenter.default.removeObserver(uiThemeObserver)
            self.uiThemeObserver = nil
        }
        skinSelection.clear()
        mouseCapture.cancel(notifySkin: false)
        isTerminating = true
        NewSkinWindowController.window(for: self)?.close()
        menuBarPanel.close()
        let deadline = Date().addingTimeInterval(budget)
        for session in studioSessions.values {
            // Every step is written as it is made; anything still waiting is written now.
            _ = try? session.diskSync.flush()
            session.closeStudioSkin()
        }
        let closing = Array(sortedControllers.reversed())
        let orderedDeadline = deadline.addingTimeInterval(-min(Self.terminationWorkerReserve, max(0, budget) / 4))
        var stalledWorkers: Set<ObjectIdentifier> = []
        for (index, c) in closing.enumerated() {
            c.stop()
            if threading == .pool {
                // A closing skin may send another skin a bang. Let it enqueue those messages before the next
                // skin's close is queued. Only reserve time when another, independent worker still needs to close.
                // This is one global cutoff, not a short per-skin timeout: ordinary close actions keep their order.
                let worker = ObjectIdentifier(c.runtime.executor)
                guard !stalledWorkers.contains(worker) else { continue }
                let hasOtherWorker = closing.dropFirst(index + 1).contains {
                    let other = ObjectIdentifier($0.runtime.executor)
                    return other != worker && !stalledWorkers.contains(other)
                }
                let limit = hasOtherWorker ? orderedDeadline : deadline
                if !c.runtime.waitUntilClosed(before: limit) {
                    stalledWorkers.insert(worker)
                    Log.write("Closing remaining skins without waiting longer for this worker's close action",
                              level: .warning, source: c.config)
                }
            }
        }
        let late = closing.filter { !$0.runtime.waitUntilClosed(before: deadline) }.map(\.config)
        if !late.isEmpty {
            Log.write("Quitting without waiting longer for \(late.joined(separator: ", ")) to close", level: .warning)
        }
        // Every skin stopped: nothing is watched any more.
        outsidePointer.needsChanged()
        return late
    }

    /// Opening the app again (Finder, Spotlight, Launchpad, its Dock icon while the editor or Settings is open) while
    /// it runs: the skin editor, Settings or a code window that is open comes back — out of the Dock when it was
    /// minimized; with none of them open, the Manage window (macOS may hide the menu bar icon, so this is the way back
    /// in).
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard !isDuplicateInstance, !isTerminating else { return false }
        guard layoutCommandsReady else {
            receiveLayoutCommand(.reopen([])) { _ in }
            return false
        }
        if let window = reopenableWindow {
            if presentsWindows {
                NSApp.activate(ignoringOtherApps: true)
                if window.isMiniaturized { window.deminiaturize(nil) }
                window.makeKeyAndOrderFront(nil)
            }
            return false
        }
        showManageWindow(selecting: nil, file: nil)
        return false
    }

    /// The window a reopen brings back (nil: none is open).
    var reopenableWindow: NSWindow? {
        Self.reopenTarget(editor: StudioWindowController.window(for: self)?.window,
                          settings: SettingsWindowController.openWindow,
                          debug: DebugWindowController.openWindow,
                          newSkin: NewSkinWindowController.window(for: self)?.window,
                          codeWindows: codeFileWindows.compactMap(\.window)) { $0.isVisible || $0.isMiniaturized }
    }

    /// The skin editor, else Settings, Debug, About, New skin or the latest code window — the first that `isOpen`
    /// (shown, or minimized in the Dock).
    static func reopenTarget(editor: NSWindow?, settings: NSWindow?, debug: NSWindow? = nil,
                             about: NSWindow? = nil, newSkin: NSWindow? = nil, codeWindows: [NSWindow],
                             isOpen: (NSWindow) -> Bool) -> NSWindow? {
        ([editor, settings, debug, about, newSkin].compactMap { $0 } + codeWindows.reversed()).first(where: isOpen)
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard !isDuplicateInstance else { return }
        if launched { installer.open(CodeEditorRouter.routeOpenedFiles(urls, app: self)) } else { pendingOpenURLs += urls }
    }

    /// Loads the skins of the last session, one after another (`activateInOrder`). On the very first launch (no skin
    /// has any state yet) the first-run layout's skins at their places (`loadFirstRunLayout`); without one, the Clock
    /// alone. `then`: once the last one has started (at once with the main executor).
    func loadActiveSkins(then: (() -> Void)? = nil) {
        var active = state.activeConfigs
        // A layout may name a config that was not installed when it was loaded. Resolve its retained one-based
        // variant once it becomes available; an invalid index never falls through to activate's default variant.
        active = active.compactMap { item in
            guard item.state.file.isEmpty, let index = item.state.activeVariant else { return item }
            guard let entry = config(named: item.config) else { return nil }
            let variants = LayoutStateCodec.variants(in: entry)
            guard index > 0, index <= variants.count else { return nil }
            state.update(item.config) { $0.file = variants[index - 1] }
            return (item.config, state.skin(item.config) ?? item.state)
        }
        if active.isEmpty && state.data.skins.isEmpty && !state.data.hasLoadedLayout {
            let layout = firstRunLayout()
            if let first = layout.first {
                // Known before the first one loads: `then` shows the Manage window on it.
                firstRunSelection = first.config
                loadFirstRunLayout(layout, then: then)
                restack()
                return
            }
            state.update(DefaultSkins.firstClock.config) { $0.file = DefaultSkins.firstClock.file; $0.active = true }
            active = state.activeConfigs
        }
        activateInOrder(active.map { ($0.config, $0.state.file) }) { [weak self] in
            self?.restack()
            then?()
        }
        restack()
    }

    /// Loads the skins of `items` (config, file) one after another, each once the one before has started (or its load
    /// failed, or it was unloaded meanwhile), as the main thread always has: with the main executor each load is over
    /// when `activate` returns, and a skin's OnRefreshAction sees only the skins loaded before it. On the engine thread
    /// the loads would otherwise all be asked for at once, and a skin's `!DeactivateConfig` for a config further down
    /// the list (Enigma's Dock unloads its Menu when it loads) would unload a skin that had not loaded yet, which then
    /// never showed. `each`: every window made, with the index of its item (the first-run layout places it). `done`:
    /// after the last one settled (at once with the main executor). Main thread.
    func activateInOrder(_ items: [(config: String, file: String?)],
                         exactFile: Bool = false, thenMoveTo position: ((Int) -> WidgetPosition?)? = nil,
                         each: ((SkinWindowController, Int) -> Void)? = nil, done: @escaping () -> Void) {
        for (index, item) in items.enumerated() {
            inTurn { app in
                guard let c = app.activate(config: item.config, file: item.file, fade: true, restack: false,
                                          thenMoveTo: position?(index), exactFile: exactFile) else {
                    return nil
                }
                each?(c, index)
                return c
            }
        }
        inTurn { _ in
            done()
            return nil
        }
    }

    // MARK: Loads one after another

    /// Loads (and reloads) waiting for their turn (`inTurn`), and whether one is under way.
    private var turns: [(AppController) -> SkinWindowController?] = []
    private var isTakingTurns = false
    /// What `later` was asked for while loads were taken in turn: run once the last of them settled, in order.
    private var afterTurns: [(AppController) -> Void] = []

    /// Runs `load` — an `activate` or a `refresh`, which returns the window it made — once every load asked for this
    /// way before it has settled: its skin started, its load failed, or it was unloaded (`whenSettled`). Main thread.
    ///
    /// On the main thread each load is over before the next begins, and a skin's OnRefreshAction sees only the skins
    /// loaded before it. A skin on the engine thread starts after `activate` returned, so loads asked for together
    /// (the session's skins at launch, Refresh All, `!RefreshGroup`, the `[!Refresh]` of every skin that follows the
    /// appearance, an installer loading a suite again) would otherwise all be registered before any of them loaded:
    /// Enigma's Dock unloads its Menu when it loads, and would then unload the Menu's new copy. With the main executor
    /// `load` runs at once, as before, unless an earlier load is still settling.
    func inTurn(_ load: @escaping (AppController) -> SkinWindowController?) {
        turns.append(load)
        takeTurns()
    }

    private func takeTurns() {
        guard !isTakingTurns else { return }
        isTakingTurns = true
        while !turns.isEmpty {
            let load = turns.removeFirst()
            if let c = load(self), c.isStarting {
                c.whenSettled { [weak self] in
                    guard let self else { return }
                    self.isTakingTurns = false
                    self.takeTurns()
                }
                return
            }
        }
        isTakingTurns = false
        let waiting = afterTurns
        afterTurns = []
        for body in waiting { later(body) }
    }

    /// `refresh`, in turn with the other loads asked for together (`inTurn`): the bangs' `!Refresh` and
    /// `!RefreshGroup`, and the appearance's `[!Refresh]`.
    func refreshInTurn(_ c: SkinWindowController) {
        inTurn { $0.refresh(c) }
    }

    /// Whether `activate` would make a window for `config` and `file`: the config exists and has an .ini file to load.
    func canActivate(config: String, file: String?) -> Bool {
        guard let entry = self.config(named: config) else { return false }
        return self.file(toLoad: file, of: entry) != nil
    }

    // MARK: System events

    private func observeSystem() {
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.willSleepNotification) { app in
            app.systemAsleep = true
            app.applyPause()
        }
        observe(workspace, NSWorkspace.didWakeNotification) { app in
            app.systemAsleep = false
            app.systemDidWake()
            if app.presentsWindows, !app.isTerminating { app.updates.checkAutomaticallyIfDue() }
        }
        observe(workspace, NSWorkspace.screensDidSleepNotification) { app in
            app.screensAsleep = true
            app.applyPause()
        }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { app in
            app.screensAsleep = false
            app.applyPause()
        }
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { app in
            app.sessionInactive = true
            app.applyPause()
        }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { app in
            app.sessionInactive = false
            app.applyPause()
        }
        observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification) { app in
            app.screensChanged()
        }
        // `#CONFIGEDITOR#` follows Settings ▸ Editor.
        observe(NotificationCenter.default, .desksetEditorPreferencesChanged) { _ in
            EnvironmentStore.shared.publishConfigEditor()
        }
    }

    /// Lays the skins out again whenever the fonts change, whoever changed them (docs/skin-threading.md §4.4): also a
    /// layout that read its skin's font folder for the first time, or a skin loaded for a thumbnail or a dry run. Set
    /// up at launch; the self-tests' apps do without (a suite sets it up itself).
    func observeFonts() {
        observe(NotificationCenter.default, Fonts.didChangeNotification) { app in
            if Fonts.generation > app.fontsGenerationSeen { app.fontsChanged() }
        }
    }

    /// Publishes the appearance skins see (`MacAppearance`) and watches it: macOS switching between light and dark
    /// (the app's effective appearance) and the accent color changing (`NSColor.systemColorsDidChangeNotification`)
    /// run `appearanceChanged`; the 12/24-hour clock, the first day of the week and the temperature unit changing run
    /// `regionalSettingsChanged` (Foundation's locale change, and the preference keys behind them). A new time zone
    /// drops Foundation's cached one, so `Location=timezone` finds the new zone's city. Set up at launch; the
    /// self-tests' apps do without (a suite sets it up itself).
    func observeAppearance() {
        appearanceSeen = MacAppearance.current.refresh()
        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.appearanceChanged() }
        }
        observe(NotificationCenter.default, NSColor.systemColorsDidChangeNotification) { app in app.appearanceChanged() }
        observe(NotificationCenter.default, NSLocale.currentLocaleDidChangeNotification) { app in
            app.regionalSettingsChanged()
        }
        regionalDefaults = RegionalDefaultsObserver { [weak self] in self?.regionalSettingsChanged(recheck: true) }
        observe(NotificationCenter.default, .NSSystemTimeZoneDidChange) { _ in NSTimeZone.resetSystemTimeZone() }
    }

    /// The clock, week or temperature setting may have changed (System Settings → General → Date & Time, Language &
    /// Region): worked out again (`MacRegional`) and passed on like an appearance change, so skins that use
    /// `#MACCLOCKHOURS#`, `#MACFIRSTWEEKDAY#` or `#MACTEMPERATUREUNIT#` run their `MacOnAppearanceChangeAction`.
    /// `recheck`: a preference key changed, which Foundation's current locale may not show yet — look once more a
    /// second later. Main thread.
    func regionalSettingsChanged(recheck: Bool = false) {
        MacRegional.refresh()
        appearanceChanged()
        guard recheck else { return }
        regionalRecheck?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MacRegional.refresh()
            self?.appearanceChanged()
        }
        regionalRecheck = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    /// The appearance, the accent color or a clock, week or temperature setting may have changed: the new values are
    /// published, and when they differ from what the skins last saw, every skin that follows the appearance (it uses an
    /// appearance variable or writes an action of its own) runs its `MacOnAppearanceChangeAction`
    /// (`Skin.appearanceDidChange()`: `[!Refresh]` by default), where it is owned. Other skins are left alone.
    /// Main thread.
    func appearanceChanged() {
        DesktopInputs.appearance.refresh()
        let now = MacAppearance.current.refresh()
        guard now != appearanceSeen else { return }
        appearanceSeen = now
        for c in sortedControllers where !c.isStopped { c.runtime.send(.appearanceChanged) }
        // The Studio's own instances follow the appearance as the desktop copies do.
        for session in studioSessions.values { session.studioSkin?.appearanceDidChange() }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         _ body: @escaping (AppController) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            if let self { body(self) }
        }
        observers.append((center, token))
    }

    /// Sleep, display sleep and fast user switching stop all skin timers; they resume with an immediate update.
    /// Audio capture (AudioLevel, AppVolume peaks) stops meanwhile too: nothing would read it, and macOS would keep
    /// showing its recording indicator.
    private func applyPause() {
        audioEngine.setSuspended(updatesPaused)
        for c in controllers.values {
            c.publishFacts()
            if updatesPaused { c.pauseUpdates() } else { c.resumeUpdates(updateNow: true) }
        }
        for session in studioSessions.values { session.setUpdatesPaused(updatesPaused) }
    }

    private func systemDidWake() {
        Log.write("System woke from sleep")
        audioEngine.setSuspended(updatesPaused)
        for c in controllers.values {
            c.systemDidWake()
            if updatesPaused { c.pauseUpdates() }
        }
        for session in studioSessions.values { session.studioSkin?.systemDidWake() }
    }

    /// The capture engine suspended with skin updates (replaced in tests).
    var audioEngine = AudioCaptureEngine.shared

    /// Sets the pause reasons the system notifications set (tests) and applies them.
    func simulatePause(systemAsleep: Bool? = nil, screensAsleep: Bool? = nil, sessionInactive: Bool? = nil) {
        if let systemAsleep { self.systemAsleep = systemAsleep }
        if let screensAsleep { self.screensAsleep = screensAsleep }
        if let sessionInactive { self.sessionInactive = sessionInactive }
        applyPause()
    }

    /// Displays were connected, disconnected or rearranged.
    func screensChanged() {
        EnvironmentStore.shared.publishScreens()
        DesktopInputs.mainScreenDesktop.refresh()
        DesktopInputs.displayDesktops.refresh()
        DesktopInputs.allScreenDesktops.refresh()
        for c in controllers.values { c.screensChanged() }
    }

    // MARK: Skins

    /// All configs under the Skins folder (cached; `rescanLibrary()` refreshes).
    var library: [SkinConfig] {
        if let cachedLibrary { return cachedLibrary }
        let scanned = SkinLibrary.scan(skinsDirectory)
        cachedLibrary = scanned
        return scanned
    }

    func rescanLibrary() {
        cachedLibrary = nil
        notifyChanged()
    }

    /// The menu and Manage entry points discover filesystem changes without refreshing running skins.
    @discardableResult
    func discoverSkins() -> Bool {
        let scanned = SkinLibrary.scan(skinsDirectory)
        let changed = cachedLibrary != scanned
        cachedLibrary = scanned
        if changed { notifyChanged() }
        return changed
    }

    /// A config by name (case-insensitive). An unknown name rescans the Skins folder (new folders may have been
    /// added in Finder), at most every few seconds so a skin asking for a missing config on every update cannot
    /// keep the disk busy.
    func config(named name: String) -> SkinConfig? {
        let key = SkinLibrary.normalizedConfigName(name)
        if let hit = library.first(where: { $0.name.caseInsensitiveCompare(key) == .orderedSame }) { return hit }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastMissRescan > 3 else { return nil }
        lastMissRescan = now
        cachedLibrary = nil
        return library.first { $0.name.caseInsensitiveCompare(key) == .orderedSame }
    }

    func controller(for config: String) -> SkinWindowController? {
        controllers[SkinLibrary.normalizedConfigName(config).lowercased()]
    }

    /// Active skins sorted by load order, then their layout's section order.
    var sortedControllers: [SkinWindowController] {
        let indices = Dictionary(uniqueKeysWithValues: state.orderedConfigs.enumerated().map {
            ($0.element.config.lowercased(), $0.offset)
        })
        return controllers.values.sorted {
            let a = $0.state, b = $1.state
            let aKey = $0.config.lowercased(), bKey = $1.config.lowercased()
            return (a.loadOrder, indices[aKey] ?? Int.max, aKey)
                < (b.loadOrder, indices[bKey] ?? Int.max, bKey)
        }
    }

    /// The shared config-name order used by the main menu and Manage's Active skins list.
    var controllersByName: [SkinWindowController] {
        sortedControllers.sorted { $0.config.localizedStandardCompare($1.config) == .orderedAscending }
    }

    /// Skins a bang's optional Config argument names: empty → `current`, `*` → every active skin, `Group=` → matching
    /// active skins in load order.
    func controllers(forConfigArgument raw: String, current: SkinWindowController?) -> [SkinWindowController] {
        if let group = SkinSection.parseGroupSelector(raw) { return controllers(inGroup: group) }
        let name = SkinLibrary.normalizedConfigName(raw)
        if name.isEmpty { return current.map { [$0] } ?? [] }
        if name == "*" { return sortedControllers }
        return controller(for: name).map { [$0] } ?? []
    }

    /// Active skins in the skin group `group` (`Group=` in `[Rainmeter]`, case-insensitive), in load order: their
    /// snapshots say.
    func controllers(inGroup group: String) -> [SkinWindowController] {
        guard !group.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return sortedControllers.filter { c in
            !c.isStopped && SnapshotAudit.check("isInSkinGroup(\(group))", c.runtime,
                                                snapshot: c.runtime.snapshot.isInSkinGroup(group),
                                                live: { $0.isInSkinGroup(group) })
        }
    }

    /// Runs `body` on the next run loop turn. Bangs load, unload and refresh skins this way: loading a skin runs its
    /// OnRefreshAction, which may refresh the skin itself or another skin whose OnRefreshAction refreshes it back —
    /// done synchronously, that recursed until the stack overflowed.
    ///
    /// While loads are taken in turn (`inTurn`), what is asked meanwhile waits until the last of them has settled, as
    /// on the main thread, where a batch of loads (Refresh All, the session's skins) ran in one turn and what their
    /// OnRefreshActions asked for ran after all of them: Enigma's Dock, refreshed before its Menu, unloads the Menu it
    /// found, which is gone by then, not the Menu's new copy.
    func later(_ body: @escaping (AppController) -> Void) {
        if isTakingTurns {
            afterTurns.append(body)
            return
        }
        DispatchQueue.main.async { [weak self] in
            if let self { body(self) }
        }
    }

    /// Configs a bang asked to load (or reload as another variant) that have not been loaded yet (lowercased name →
    /// number of scheduled loads). The skins' directory follows every change.
    private var pendingLoads: [String: Int] = [:] {
        didSet { publishDirectory() }
    }

    /// Publishes the skins' directory: the running skins in load order, the configs a bang is loading.
    func publishDirectory() {
        skinDirectory.publish(entries: sortedControllers.map { SkinDirectory.Entry(config: $0.config, runtime: $0.runtime) },
                              pendingLoads: Set(pendingLoads.keys))
    }

    /// `later` for a change that may load `config` (`!ActivateConfig`, `!ToggleConfig`). Until it has run, bangs
    /// addressed to that config wait for it (see `isLoadPending`), so `[!ActivateConfig X][!Move 10 10 X]` moves the
    /// skin it has just loaded instead of finding no such skin (or the variant it replaces). Blocks run in the order
    /// they were scheduled.
    func later(loading config: String, _ body: @escaping (AppController) -> Void) {
        let key = SkinLibrary.normalizedConfigName(config).lowercased()
        pendingLoads[key, default: 0] += 1
        later { app in
            defer {
                let left = (app.pendingLoads[key] ?? 1) - 1
                app.pendingLoads[key] = left > 0 ? left : nil
            }
            body(app)
        }
    }

    /// True when a bang has scheduled loading `config` (`later(loading:_:)`) and that has not happened yet: a bang
    /// sent to it now should be scheduled after that load (with `later`), not dropped or sent to the skin it replaces.
    func isLoadPending(_ config: String) -> Bool {
        pendingLoads[SkinLibrary.normalizedConfigName(config).lowercased()] != nil
    }

    /// Loads `file` of `config` (the last used .ini, else the first one when nil), replacing a running variant.
    /// `continuing`: the skin a refresh replaces; the Calc `Counter` "only resets when the skin is unloaded and then
    /// loaded again - not when the skin is refreshed".
    ///
    /// The window controller and its runtime are made and registered at once (bangs for the config queue behind the
    /// load on the skin's executor); the runtime loads and starts the skin and reports `.loaded` (the window's settings
    /// apply) and `.started` (`skinStarted`: the window is placed and shown, the Studio attached, the app told), or
    /// `.failed` (`skinFailed`: the config is marked inactive). With the main executor all of it happens before this
    /// returns, and a skin that cannot be loaded returns nil.
    ///
    /// `ticket`: a reload the Studio asked for (`SkinReloadTicket`). It rides on the close of the running copy and the
    /// load of the new one, and the widget's editing session hears of each (`studioReload`). `place`: where the new
    /// copy's window goes once it started (a step that moves the widget with its files).
    @discardableResult
    func activate(config rawConfig: String, file: String?, fade: Bool = false, restack: Bool = true,
                  continuing previous: SkinRuntime? = nil, ticket: SkinReloadTicket? = nil,
                  thenMoveTo place: WidgetPosition? = nil, exactFile: Bool = false) -> SkinWindowController? {
        guard !isTerminating, layouts.allowsLifecycleMutation else { return nil }
        discoverSkins()
        activating += 1
        defer { activating -= 1 }
        guard let entry = config(named: rawConfig) else {
            Log.write("Config not found: \(SkinLibrary.normalizedConfigName(rawConfig))", level: .error)
            return nil
        }
        guard let chosen = self.file(toLoad: file, of: entry, exact: exactFile) else { return nil }
        let key = entry.name.lowercased()
        let replacing = controllers[key] != nil
        // First load of this config: the skin's Default… window settings apply (its runtime reads them).
        let firstLoad = state.skin(entry.name) == nil
        let executor = skinExecutor(entry.name)
        // A skin on another thread is listed in the skins' directory once its load is queued, in one change with the
        // copy it replaces: a skin on that thread that finds it there sends behind the load (`SkinRuntime.send`), and
        // never finds the config missing in between. On the main executor the skin loads inside `load`, listed as
        // before, so that its own bangs for its group or `*` find it.
        let inline = executor.isCurrent
        if !inline { directoryHeld += 1 }
        // The copy it replaces: on another thread its window stays, showing its last frame, until the new copy has
        // started (or failed), so the widget does not vanish for the time the load takes. On the main executor both
        // happen in this turn, as before.
        var replaced: SkinWindowController?
        if let running = controllers[key] {
            controllers[key] = nil
            // A copy that has not started shows nothing yet: the window it was to replace waits for this one instead.
            let handedOver = running.isStarting ? running.takeReplacedWindow() : nil
            let keepsWindow = !inline && !running.isStarting
            running.stop(ticket: ticket, keepsWindow: keepsWindow)
            replaced = handedOver ?? (keepsWindow ? running : nil)
        }
        state.update(entry.name) {
            $0.file = chosen
            $0.active = true
        }
        let c = SkinWindowController(config: entry.name, file: chosen, app: self, executor: executor)
        controllers[key] = c
        c.restacksWhenStarted = restack
        c.moveWhenStarted = place
        c.replacedWindow = replaced
        let order = SkinLoadOrder(state: c.state, firstLoad: firstLoad, continuing: previous,
                                  presentsWindows: presentsWindows, paused: updatesPaused, ticket: ticket,
                                  placement: c.placementContext)
        if let ticket { studioReload(ticket, .loading, c) }
        c.load(order, fadeIn: fade && !replacing)
        if !inline {
            directoryHeld -= 1
            if directoryHeld == 0 { publishDirectory() }
        }
        return c.loadFailed ? nil : c
    }

    /// A skin loaded and made its first update (`.started`), and its window is placed and shown: the Studio attaches
    /// to it when it edits the config, the windows are stacked again and the app hears of it.
    func skinStarted(_ c: SkinWindowController) {
        if c.restacksWhenStarted {
            restack()
        } else if activating == 0 {
            // Started after the batch that loaded it stacked the windows (a skin on the engine thread): stacked again
            // once for all the skins that start in this turn.
            restackSoon()
        }
        Log.write("Loaded \(c.config)\\\(c.file)")
        notifyChanged()
    }

    /// A skin could not be loaded (`.failed`): its config is unloaded and marked inactive (unless another load of it
    /// came meanwhile).
    func skinFailed(_ c: SkinWindowController, error: String) {
        Log.write("Could not load \(c.config)\\\(c.file): \(error)", level: .error)
        if controller(for: c.config) === c {
            controllers[c.config.lowercased()] = nil
            state.update(c.config) { $0.active = false }
        }
        notifyChanged()
    }

    /// The .ini file `activate` loads for `file`: that file of the config (in any case), else the last used one, else
    /// the first. nil when the config has no .ini file.
    private func file(toLoad file: String?, of entry: SkinConfig, exact: Bool = false) -> String? {
        let requested = file.flatMap { f in entry.files.first { $0.caseInsensitiveCompare(f) == .orderedSame } }
        if let file, !file.isEmpty, requested == nil {
            Log.write("\(entry.name) has no file \"\(file)\"", level: .warning)
        }
        if exact { return requested }
        let remembered = state.skin(entry.name)?.file
        return requested ?? entry.files.first(where: { $0 == remembered }) ?? entry.files.first
    }

    /// `!ActivateConfig Config [File]`, sent by the skin `sender`. "If no file is specified, the next .ini file variant
    /// in the config folder is activated": a running config moves on to its next variant (one that is not running
    /// loads its last used one). Asking for the running variant brings it forward at its current Z position,
    /// without reloading it or warning. Reloading would let a skin that activates itself on load repeat endlessly.
    /// `!Refresh`, the Manage window and the menus call `activate`, which always loads.
    func activateFromBang(config rawConfig: String, file: String?, sender: String) {
        guard !isTerminating else { return }
        discoverSkins()
        guard let entry = config(named: rawConfig) else {
            Log.write("Config not found: \(SkinLibrary.normalizedConfigName(rawConfig))", level: .error)
            return
        }
        guard let chosen = self.file(toLoad: file ?? nextVariant(of: entry.name), of: entry) else { return }
        if let running = controller(for: entry.name), running.file.caseInsensitiveCompare(chosen) == .orderedSame {
            focusSkin(running)
            return
        }
        activate(config: entry.name, file: chosen, fade: true)
    }

    /// Brings this instance forward within its existing Z position. Loading waits; hidden skins remain hidden.
    func focusSkin(_ c: SkinWindowController) {
        guard !isTerminating, controller(for: c.config) === c, !c.isStopped, !c.runtime.isRetiredForLayout else { return }
        if c.isStarting {
            c.whenStarted { [weak self, weak c] in
                guard let self, let c, self.controller(for: c.config) === c else { return }
                self.focusSkin(c)
            }
            return
        }
        guard c.isStarted, !c.isHiddenByBang else { return }
        if presentsWindows && !c.window.isVisible { return }
        // A restack already queued for earlier work must finish before the focus, rather than undo it next turn.
        if restackPending != nil || windowBatchNeeds.restack { restack() }
        guard !isTerminating, controller(for: c.config) === c, !c.isStopped, !c.isHiddenByBang else { return }
        willFocusSkin?(c)
        guard presentsWindows, controller(for: c.config) === c, !c.isStopped, !c.isHiddenByBang else { return }
        c.window.orderFrontRegardless()
    }

    func deactivate(config: String, fade: Bool = false) {
        guard !isTerminating, layouts.allowsLifecycleMutation, let c = controller(for: config) else { return }
        controllers[c.config.lowercased()] = nil
        state.update(c.config) { $0.active = false }
        c.stop(fadeOut: fade)
        Log.write("Unloaded \(c.config)")
        notifyChanged()
    }

    /// Unloads this particular controller (a no-op when its config has been reloaded or unloaded meanwhile).
    func deactivate(_ c: SkinWindowController, fade: Bool = false) {
        guard controller(for: c.config) === c else { return }
        deactivate(config: c.config, fade: fade)
    }

    /// Stops a skin without marking it inactive (its files are about to be replaced by an installer, which waits for
    /// it to close: `whenClosed`).
    @discardableResult
    func suspend(config: String) -> SkinWindowController? {
        guard let c = controller(for: config) else { return nil }
        controllers[c.config.lowercased()] = nil
        c.stop()
        return c
    }

    /// Runs `body` on the main thread once every skin of `stopped` has closed (their OnCloseActions have run), or once
    /// `timeout` has passed (a skin that does not close in time is logged): at once when they have (the main executor).
    func whenClosed(_ stopped: [SkinWindowController], timeout: TimeInterval, _ body: @escaping () -> Void) {
        var waiting = Set(stopped.map { ObjectIdentifier($0.runtime) })
        var done = false
        func finish() {
            guard !done else { return }
            done = true
            body()
        }
        guard !waiting.isEmpty else { return finish() }
        for c in stopped {
            let id = ObjectIdentifier(c.runtime)
            c.runtime.whenClosed {
                waiting.remove(id)
                if waiting.isEmpty { finish() }
            }
        }
        guard !done else { return }
        let names = stopped.map(\.config)
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
            guard !done else { return }
            Log.write("Going on without waiting longer for \(names.joined(separator: ", ")) to close", level: .warning)
            finish()
        }
    }

    /// The .ini file after the running one of `config` in its folder (after the last one: the first), nil when the
    /// config is not running.
    func nextVariant(of config: String) -> String? {
        guard let running = controller(for: config), let entry = self.config(named: config), !entry.files.isEmpty
        else { return nil }
        let index = entry.files.firstIndex { $0.caseInsensitiveCompare(running.file) == .orderedSame } ?? -1
        return entry.files[(index + 1) % entry.files.count]
    }

    /// Loads `c`'s skin again (a new window controller and runtime), when it is the one running for its config: the
    /// new window (nil when `c` is not running any more or the load failed on the main executor).
    @discardableResult
    func refresh(_ c: SkinWindowController) -> SkinWindowController? {
        refresh(c, ticket: nil, thenMoveTo: nil)
    }

    /// `refresh` for a reload the Studio asked for (`ticket`), and where the window goes once the new copy started
    /// (`place`; see `activate`).
    @discardableResult
    func refresh(_ c: SkinWindowController, ticket: SkinReloadTicket?, thenMoveTo place: WidgetPosition?)
        -> SkinWindowController? {
        guard controller(for: c.config) === c else { return nil }
        return activate(config: c.config, file: c.file, continuing: c.runtime, ticket: ticket, thenMoveTo: place)
    }

    /// A copy of a widget went through a step of a reload the Studio asked for (`SkinReloadEvent`): the widget's
    /// editing session hears of it, whenever and in whatever order the copies get there. Main thread.
    func studioReload(_ ticket: SkinReloadTicket, _ event: SkinReloadEvent, _ c: SkinWindowController) {
        studioSessions[SkinLibrary.normalizedConfigName(c.config).lowercased()]?.reload(ticket, event, from: c)
    }

    /// "Refresh all": image files are decoded again (a skin author may have edited them), font folders are read
    /// again (fonts added, replaced or removed in `@Resources/Fonts`) and every skin reloads. What each skin's renderer
    /// kept (text layouts, processed Rotator images: `SkinRenderContext`) goes with the skin it replaces.
    func refreshAll(rescan: Bool) {
        Images.purge()
        Fonts.rescanAllFolders()
        let fonts = Fonts.generation
        if rescan { cachedLibrary = nil }
        // One after another (`inTurn`): each skin's OnRefreshAction sees the others as the main thread showed them.
        for c in sortedControllers { refreshInTurn(c) }
        // Every skin is loaded again with these fonts.
        fontsGenerationSeen = max(fontsGenerationSeen, fonts)
        inTurn { app in
            app.restack()
            app.notifyChanged()
            return nil
        }
    }

    /// `activate` calls under way (a skin of the main executor starts inside them).
    private var activating = 0
    private var restackPending: NSObject?
    /// Self-tests observe the same requests without ordering headless windows onto the person's desktop.
    var willRestackSkins: (() -> Void)?
    var willFocusSkin: ((SkinWindowController) -> Void)?

    /// `restack` on the next turn, once for everything asking before then.
    private func restackSoon() {
        guard restackPending == nil else { return }
        let ticket = NSObject()
        restackPending = ticket
        later { app in
            guard app.restackPending === ticket else { return }
            app.restack()
        }
    }

    /// Orders skins that share a Position by load order (higher in front), without moving them relative to
    /// other applications' windows.
    func restack() {
        restackPending = nil
        windowBatchNeeds.restack = false
        willRestackSkins?()
        guard presentsWindows else { return }
        let items = sortedControllers.filter(\.isShown)
        for level in -2...2 {
            let group = items.filter { $0.state.alwaysOnTop == level }
            for (below, above) in zip(group, group.dropFirst()) {
                above.window.order(.above, relativeTo: below.window.windowNumber)
            }
        }
    }

    /// A skin's window settings changed (menu, Manage window or bang).
    func skinSettingsChanged() {
        notifyChanged()
    }

    // MARK: Window changes from skins

    private var windowBatchDepth = 0
    private var windowBatchNeeds = (restack: false, settingsChanged: false)
    private var windowBatchFlushQueued = false

    /// Runs `body`, in which skins' window bangs are applied (`SkinWindowController.applyWindowChange`), as one batch:
    /// the windows are stacked again and the app hears of changed settings once, at the end, as for one bang for a
    /// group of skins. Re-entrant.
    func batchingWindowChanges(_ body: () -> Void) {
        windowBatchDepth += 1
        body()
        windowBatchDepth -= 1
        if windowBatchDepth == 0 { flushWindowChanges() }
    }

    /// A skin's window change needs the windows stacked again, or the app told of changed settings: at the end of the
    /// batch it came in; one that came on its own (queued from a skin's thread) after the others queued with it.
    func windowChangesNeed(restack: Bool = false, settingsChanged: Bool = false) {
        if restack { windowBatchNeeds.restack = true }
        if settingsChanged { windowBatchNeeds.settingsChanged = true }
        guard windowBatchDepth == 0, !windowBatchFlushQueued else { return }
        windowBatchFlushQueued = true
        later { app in
            app.windowBatchFlushQueued = false
            app.flushWindowChanges()
        }
    }

    private func flushWindowChanges() {
        let needs = windowBatchNeeds
        windowBatchNeeds = (false, false)
        if needs.settingsChanged { skinSettingsChanged() }
        if needs.restack { restack() }
    }

    /// A skin registered fonts: skins laid out before may have measured their text with a fallback font, so their
    /// meters are laid out (and drawn) again with the fonts now available. `except`: the skin that registered them,
    /// which was laid out with them.
    func fontsChanged(except registering: SkinWindowController? = nil) {
        fontsGenerationSeen = max(fontsGenerationSeen, Fonts.generation)
        // Measure text again and recompute fixed window sizes (skins laid out with a fallback font), each skin where it
        // is owned: at once when that is here.
        for c in controllers.values where !c.isStopped && c !== registering { c.runtime.send(.fontsChanged) }
        for session in studioSessions.values { session.studioSkin?.fontsDidChange() }
    }

    func notifyChanged() {
        NotificationCenter.default.post(name: .desksetSkinsChanged, object: self)
    }

    /// Told on the next turn, once however many there were.
    private var detailsChangePending = false

    /// A running skin's compatibility notes or metadata changed (its snapshot says): the Manage window and the menus
    /// hear of it on the next turn, not in the middle of the skin's work.
    func skinDetailsChanged() {
        guard !detailsChangePending else { return }
        detailsChangePending = true
        later { app in
            app.detailsChangePending = false
            app.notifyChanged()
        }
    }

    // MARK: Windows

    func showManageWindow(selecting config: String?, file: String?, tab: ManageWindowController.Tab = .skins) {
        discoverSkins()
        let controller = manageWindow ?? ManageWindowController(app: self)
        manageWindow = controller
        controller.prepareForPresentation()
        controller.selectTab(tab)
        if let config { controller.select(config: config, file: file) }
        bringToFront(controller)
    }

    /// Opens the Studio on a loaded skin (moving it from another skin if it was open).
    func showInspector(for c: SkinWindowController) {
        // A skin loading on the engine thread has no place and no first update yet: the Studio opens once it started
        // (at once with the main executor, where `activate` returns a started skin).
        guard !c.isStarting else {
            return c.whenStarted { [weak self, weak c] in
                guard let self, let c, self.controller(for: c.config) === c else { return }
                self.showInspector(for: c)
            }
        }
        StudioWindowController.show(for: c, app: self)
    }

    /// Activates the app and brings the window in front of the other apps' windows (a menu of the menu bar icon or
    /// a click on a skin does not activate the app, and an inactive app's window stays behind the active app's).
    func bringToFront(_ controller: NSWindowController) {
        (controller as? ManageWindowController)?.prepareForPresentation()
        lastBroughtToFront = controller.window
        guard presentsWindows, let window = controller.window else { return }
        activateApp(for: controller)
        if window.isMiniaturized { window.deminiaturize(nil) }
        controller.showWindow(nil)
        window.makeKeyAndOrderFront(nil)
    }

    /// Makes the app active, with a Dock icon and menu bar while the window is open (`AppActivation`).
    func activateApp(for controller: NSWindowController) {
        guard presentsWindows, let window = controller.window else { return }
        AppActivation.track(window)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// The editing session of a widget (made the first time the Studio edits it; kept until the app quits, with the
    /// widget's undo stack).
    func editingSession(for config: String) -> EditingSession {
        let key = SkinLibrary.normalizedConfigName(config).lowercased()
        if let session = studioSessions[key] { return session }
        let session = EditingSession(config: SkinLibrary.normalizedConfigName(config), app: self)
        studioSessions[key] = session
        return session
    }

    /// Opens a text file no running skin reads in a code window of the built-in editor (one per file; an open one
    /// comes to the front), at `line`. False when the file cannot be read.
    @discardableResult
    func showCodeFile(_ file: URL, line: Int?) -> Bool {
        let key = CodeEditorRouter.comparablePath(file)
        let controller: CodeFileWindowController
        if let open = codeFileWindows.first(where: { CodeEditorRouter.comparablePath($0.file) == key }) {
            controller = open
        } else {
            do {
                controller = try CodeFileWindowController(file: file, app: self)
            } catch {
                Log.write("Code editor: cannot open \(file.path): \(error.localizedDescription)", level: .warning)
                return false
            }
            codeFileWindows.append(controller)
        }
        bringToFront(controller)
        controller.reveal(line: line)
        return true
    }

    func codeFileWindowDidClose(_ controller: CodeFileWindowController) {
        codeFileWindows.removeAll { $0 === controller }
    }

    /// The Manage window when it is open (sheets attach to it).
    var visibleManageWindow: NSWindow? {
        guard let w = manageWindow?.window, w.isVisible else { return nil }
        return w
    }

    @discardableResult
    func showAbout(tab: AboutWindowController.Tab = .version) -> SettingsWindowController {
        SettingsWindowController.show(app: self, pane: .about)
    }

    /// Rainmeter 5.0 `!About [TabName]` compatibility routing: no argument (or `Log` / `Skins` / `Measures` / `Plugins`)
    /// opens the `Debug` window on the corresponding tab; `Version` opens `About Deskset`.
    func handleAboutBang(_ rawTab: String?) {
        handleAboutTab(AboutWindowController.Tab.parse(rawTab))
    }

    func handleAboutTab(_ tab: AboutWindowController.Tab) {
        switch tab {
        case .version:
            _ = showAbout(tab: .version)
        case .log:
            _ = showDebug(tab: .log)
        case .skins:
            _ = showDebug(tab: .skins)
        case .plugins:
            _ = showDebug(tab: .plugins)
        }
    }

    @discardableResult
    func showDebug(tab: DebugWindowController.Tab = .log, config: String? = nil) -> DebugWindowController {
        let normalized = config.map(SkinLibrary.normalizedConfigName)
        return DebugWindowController.show(app: self, tab: tab,
                                          config: normalized?.isEmpty == false ? normalized : nil)
    }

    /// The last alert asked for (title, text), also in headless mode (tests).
    private(set) var lastAlert: (title: String, text: String)?

    func alert(_ title: String, _ text: String, style: NSAlert.Style = .warning) {
        lastAlert = (title, text)
        guard presentsWindows else {
            Log.write("\(title): \(text)", level: .warning)
            return
        }
        let a = NSAlert()
        a.alertStyle = style
        a.messageText = title
        a.informativeText = text
        AppTheme.apply(state.uiTheme, to: a.window)
        if let window = visibleManageWindow {
            a.beginSheetModal(for: window)
        } else {
            NSApp.activate(ignoringOtherApps: true)
            a.runModal()
        }
    }

    // MARK: Status item

    private func updateUpdateIndicator() {
        let release = updates.availableRelease
        statusItem?.button?.toolTip = release.map { L("Deskset %@ is available", $0.version.description) } ?? "Deskset"
        statusItem?.button?.title = release == nil ? "" : "•"
        statusItem?.length = release == nil ? NSStatusItem.squareLength : NSStatusItem.variableLength
        if let menu = NSApp.mainMenu?.items.first?.submenu {
            for item in menu.items where item.action == #selector(checkForUpdatesAction) {
                item.title = updates.menuTitle
            }
        }
        menuBarPanel.refreshIfLoaded()
    }

    /// Branded native notices, also inspectable in headless tests. Automatic checks never report network failures.
    @discardableResult
    func showUpdateNotice(_ notice: AppUpdateController.Notice, automatic: Bool) -> Bool {
        guard !updateAlertVisible else { return false }
        // Don't interrupt an installation or an editor's save confirmation with another modal loop.
        if automatic, NSApp.modalWindow != nil || NSApp.windows.contains(where: { $0.attachedSheet != nil }) {
            return false
        }
        let presentation = updateNoticePresentation(notice)
        lastAlert = (presentation.title, presentation.text)
        guard presentsWindows else { return true }
        let alert = makeUpdateAlert(notice)
        updateAlertVisible = true
        defer { updateAlertVisible = false }
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if case .available(let release) = notice {
            switch response {
            case .alertFirstButtonReturn:
                updateFlow.start(release)
            case .alertSecondButtonReturn:
                updates.skipUpdate(release)
            default:
                break
            }
        }
        return true
    }

    struct UpdateNoticePresentation {
        let title: String
        let text: String
        let style: NSAlert.Style
        let buttons: [String]
    }

    /// Keep headless tests independent of NSAlert's system icon service.
    func updateNoticePresentation(_ notice: AppUpdateController.Notice) -> UpdateNoticePresentation {
        let title: String
        let text: String
        var style = NSAlert.Style.informational
        var offersUpdate = false
        switch notice {
        case .available(let release):
            title = L("Deskset %@ is available", release.version.description)
            text = L("A newer version is ready to download for this Mac: version %@ → %@. Deskset asks before it restarts, and your skins, layouts, and settings are kept.", updates.currentVersion, release.version.description)
            offersUpdate = true
        case .upToDate:
            title = L("Deskset is up to date")
            text = L("You’re running the latest release available for this Mac. Installed version %@.", updates.currentVersion)
        case .noRelease:
            title = L("No release available")
            text = L("There is no public release available yet. Please check again later.")
        case .failed(let message):
            style = .warning
            title = L("Couldn’t check for updates")
            text = message + "\n\n" + L("Your installed copy (%@) has not been changed.", updates.currentVersion)
        }
        return UpdateNoticePresentation(title: title, text: text, style: style,
                                        buttons: offersUpdate ? [L("Update"), L("Skip This Version"), L("Close")] : [L("Close")])
    }

    func makeUpdateAlert(_ notice: AppUpdateController.Notice) -> AppMaintenancePanel {
        let presentation = updateNoticePresentation(notice)
        let alert = AppMaintenancePanel()
        AppTheme.apply(state.uiTheme, to: alert.window)
        alert.window.title = L("Deskset Updates")
        alert.alertStyle = presentation.style
        alert.messageText = presentation.title
        switch notice {
        case .available(let release):
            alert.content.badgeText = AppUpdateAsset.processorName
            alert.informativeText = L("A newer version is ready to download for this Mac.")
            alert.content.configureTwoRowCard(
                leftLabel: L("Version"),
                oldVersion: updates.currentVersion,
                mainValue: "→  \(release.version.description)",
                rightMeta: L("Asks before restart"),
                rightMetaAccent: true,
                bottomNote: L("Your skins, layouts, and settings will be kept.")
            )
            alert.content.footnote.stringValue = ""
        case .upToDate:
            alert.content.badgeText = ""
            alert.informativeText = L("You’re running the latest release available for this Mac.")
            alert.content.configureSingleRowCard(
                leftLabel: L("Installed version"),
                mainValue: updates.currentVersion,
                rightMeta: AppUpdateAsset.processorName,
                rightMetaAccent: false
            )
            alert.content.footnote.stringValue = updates.automaticallyChecks ? L("Checked just now") : L("Automatic update checks are off")
        case .noRelease:
            alert.content.badgeText = ""
            alert.informativeText = L("There is no public release available for this Mac yet.")
            alert.content.configureSingleRowCard(
                leftLabel: L("Installed version"),
                mainValue: updates.currentVersion,
                rightMeta: AppUpdateAsset.processorName,
                rightMetaAccent: false
            )
            alert.content.footnote.stringValue = L("Please check again later")
        case .failed(let message):
            alert.content.badgeText = ""
            alert.informativeText = L("Your installed copy (%@) has not been changed.", updates.currentVersion)
            alert.content.configureErrorCard(
                message: message,
                bottomNote: L("Try again later using Check for Updates.")
            )
            alert.content.footnote.stringValue = L("Installed: %@", updates.currentVersion)
        }
        for title in presentation.buttons { alert.addButton(withTitle: title) }
        if alert.buttons.count == 3 {
            alert.buttons[1].toolTip =
                L("Stop automatic reminders for this version. You can still use Check for Updates.")
            alert.buttons[2].toolTip = L("Close for now. The next daily check can remind you again.")
        }
        return alert
    }

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = AppIcon.statusBarImage()
            button.toolTip = "Deskset"
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        statusMenu.delegate = self
        statusItem = item
    }

    @objc private func statusItemClicked(_ sender: Any?) {
        let event = NSApp.currentEvent
        handleStatusItemClick(type: event?.type ?? .leftMouseUp, modifiers: event?.modifierFlags ?? [])
    }

    func handleStatusItemClick(type: NSEvent.EventType, modifiers: NSEvent.ModifierFlags) {
        if type == .rightMouseUp || type == .rightMouseDown {
            menuBarPanel.toggle(relativeTo: statusItem?.button)
        } else if modifiers.contains(.control) {
            menuBarPanel.close()
            showDebug(tab: .log)
        } else {
            menuBarPanel.close()
            showManageWindow(selecting: nil, file: nil)
        }
    }

    /// Self-tests: intercepts menus popped up by `!SkinMenu`, `!SkinCustomMenu` and `!TrayMenu` without blocking on
    /// `NSMenu.popUp`. Main thread.
    var popUpMenuForTesting: ((NSMenu) -> Void)?

    func showMainMenu(completion: (() -> Void)? = nil) {
        let menu = NSMenu()
        buildMainMenu(menu)
        popUpMenu(menu, completion: completion)
    }

    func popUpMenu(_ menu: NSMenu, completion: (() -> Void)? = nil) {
        let session = PopUpMenuSession(completion)
        AppController.attachMenuSession(session, to: menu)
        if let hook = popUpMenuForTesting {
            hook(menu)
            session.finish()
            return
        }
        guard presentsWindows else {
            session.finish()
            return
        }
        let selected = menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        if !selected || session.customActionSent {
            session.finish()
        } else {
            session.popUpReturned = true
            later { _ in session.finish() }
        }
    }

    private static func attachMenuSession(_ session: PopUpMenuSession, to menu: NSMenu) {
        for item in menu.items {
            (item.representedObject as? CustomMenuAction)?.session = session
            if let submenu = item.submenu {
                attachMenuSession(session, to: submenu)
            }
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusMenu else { return }
        buildMainMenu(menu)
    }

    func buildMainMenu(_ menu: NSMenu) {
        discoverSkins()
        menu.removeAllItems()
        AppTheme.apply(state.uiTheme, to: menu)
        menu.addItem(item(L("Manage Skins…"), #selector(manageAction), key: ","))
        menu.items.last?.keyEquivalentModifierMask = [.command, .shift]
        menu.addItem(.separator())

        let skinsItem = NSMenuItem(title: L("Skins"), action: nil, keyEquivalent: "")
        skinsItem.submenu = skinsSubmenu()
        menu.addItem(skinsItem)
        menu.addItem(favoritesMenuItem())
        let layoutsItem = NSMenuItem(title: L("Layouts"), action: nil, keyEquivalent: "")
        layoutsItem.submenu = layoutsMenu()
        menu.addItem(layoutsItem)

        let active = controllersByName
        if !active.isEmpty {
            menu.addItem(.separator())
            menu.addItem(withTitle: L("Loaded Skins"), action: nil, keyEquivalent: "").isEnabled = false
            for c in active {
                let item = NSMenuItem(title: c.config, action: nil, keyEquivalent: "")
                item.submenu = skinMenu(for: c, includeCustomItems: false, discoverLibrary: false)
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())
        menu.addItem(item(L("Refresh All"), #selector(refreshAllAction), key: "r"))
        menu.addItem(item(L("Install Skin…"), #selector(installSkinAction)))
        menu.addItem(item(L("Open Skins Folder"), #selector(openSkinsFolderAction)))
        menu.addItem(item(L("Debug"), #selector(debugAction)))
        menu.addItem(.separator())
        let login = item(L("Launch at Login"), #selector(toggleLaunchAtLoginAction))
        login.state = LaunchAtLogin.isEnabled ? .on : .off
        if !LaunchAtLogin.isAvailable {
            login.isEnabled = false
            login.toolTip = L("Available when Deskset runs as an installed app.")
        }
        menu.addItem(login)
        menu.addItem(item(L("Settings…"), #selector(settingsAction), key: ","))
        if let release = updates.availableRelease {
            menu.addItem(item(L("Update to Deskset %@…", release.version.description), #selector(showAvailableUpdateAction)))
        }
        menu.addItem(item(updates.menuTitle, #selector(checkForUpdatesAction)))
        menu.addItem(item(L("About Deskset"), #selector(aboutAction)))
        menu.addItem(item(L("Help"), #selector(helpAction)))
        menu.addItem(item(L("Quit Deskset"), #selector(quitAction)))
        let restart = item(L("Restart Deskset"), #selector(restartAction))
        restart.isAlternate = true
        restart.keyEquivalentModifierMask = [.shift]
        menu.addItem(restart)
    }

    private func skinsSubmenu() -> NSMenu {
        let menu = NSMenu()
        let library = self.library
        if library.isEmpty {
            menu.addItem(withTitle: L("No skins installed"), action: nil, keyEquivalent: "").isEnabled = false
        }
        var roots: [String: NSMenu] = [:]
        for entry in library {
            let parts = entry.name.split(separator: "\\").map(String.init)
            let rootName = entry.rootName
            let rootMenu: NSMenu
            if let m = roots[rootName.lowercased()] {
                rootMenu = m
            } else {
                rootMenu = NSMenu()
                roots[rootName.lowercased()] = rootMenu
                let rootItem = NSMenuItem(title: rootName, action: nil, keyEquivalent: "")
                rootItem.submenu = rootMenu
                menu.addItem(rootItem)
            }
            let running = controller(for: entry.name)
            let configMenu = NSMenu()
            for file in entry.files {
                let i = item(file, #selector(toggleSkinAction(_:)))
                i.representedObject = [entry.name, file]
                i.state = running?.file == file ? .on : .off
                configMenu.addItem(i)
            }
            let title = parts.count > 1 ? parts.dropFirst().joined(separator: " › ") : rootName
            let configItem = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            configItem.submenu = configMenu
            configItem.state = running != nil ? .on : .off
            rootMenu.addItem(configItem)
        }
        return menu
    }

    private func favoritesMenuItem() -> NSMenuItem {
        let favorites = NSMenu()
        favorites.autoenablesItems = false
        for entry in library {
            for file in entry.files where isFavorite(config: entry.name, file: file) {
                let choice = item("\(entry.name)\\\(file)", #selector(favoriteSkinAction(_:)))
                choice.representedObject = [entry.name, file]
                choice.state = controller(for: entry.name)?.file.caseInsensitiveCompare(file) == .orderedSame ? .on : .off
                favorites.addItem(choice)
            }
        }
        let holder = NSMenuItem(title: L("Favorites"), action: nil, keyEquivalent: "")
        holder.submenu = favorites
        holder.isEnabled = !favorites.items.isEmpty
        return holder
    }

    /// The clicked skin's root only, keeping the same folder and INI hierarchy as Manage's skin tree.
    private func rootConfigMenu(for config: String) -> NSMenuItem? {
        guard let rootName = config.split(separator: "\\").first.map(String.init),
              let root = ManageModel.tree(library).first(where: {
                  $0.path.caseInsensitiveCompare(rootName) == .orderedSame
              }) else { return nil }
        func contents(of node: ManageModel.Node) -> NSMenu {
            let menu = NSMenu()
            menu.autoenablesItems = false
            for child in node.children {
                if child.kind == .folder {
                    let folder = NSMenuItem(title: child.name, action: nil, keyEquivalent: "")
                    folder.submenu = contents(of: child)
                    menu.addItem(folder)
                } else if let file = child.file {
                    let choice = item(file, #selector(rootConfigSkinAction(_:)))
                    choice.representedObject = [child.path, file]
                    choice.state = controller(for: child.path)?.file.caseInsensitiveCompare(file) == .orderedSame ? .on : .off
                    menu.addItem(choice)
                }
            }
            return menu
        }
        let holder = NSMenuItem(title: root.name, action: nil, keyEquivalent: "")
        holder.submenu = contents(of: root)
        return holder
    }

    /// Custom skin actions (https://docs.rainmeter.net/manual/skins/rainmeter-section/#ContextTitle), as the
    /// engine reads them when the menu opens (titles "are always dynamic"; separators, 30-character titles and the
    /// rules for invalid items are the engine's). Each item runs its action from `[Rainmeter]`.
    private func addCustomItems(_ items: [ContextMenuItem], for c: SkinWindowController, to menu: NSMenu,
                                collapseSeparators: Bool = false) {
        for entry in items {
            if entry.isSeparator {
                if collapseSeparators, menu.items.last?.isSeparatorItem != false {
                    continue
                }
                menu.addItem(.separator())
                continue
            }
            let i = item(entry.title, #selector(customContextAction(_:)))
            i.representedObject = CustomMenuAction(controller: c, action: entry.action)
            menu.addItem(i)
        }
    }

    /// What a skin's menu shows of the skin itself: its custom items, its name and the weather credit.
    struct SkinMenuFacts {
        var items: [ContextMenuItem]
        var name: String?
        var weather: (uses: Bool, updated: String?)
        /// Read from the live skin; false: from its snapshot, because the skin was busy.
        var isLive: Bool
    }

    /// How long a menu waits for a busy skin (a skin on another thread in the middle of its work) before it shows what
    /// the skin's snapshot has.
    static let menuReadTimeout: TimeInterval = 0.05

    /// The skin's custom items, name and weather credit for its menu: read from the live skin with exclusive access
    /// (the titles "are always dynamic"), or, when the skin does not let go within `menuReadTimeout`, from its
    /// snapshot (the items as of the last change of its variables, the credit without the time of the data).
    func menuFacts(for c: SkinWindowController) -> SkinMenuFacts {
        if let live = c.runtime.exclusive(timeout: AppController.menuReadTimeout, { skin in
            SkinMenuFacts(items: skin.contextMenuItems(), name: ManageModel.metadataValue(skin.metadata, "Name"),
                          weather: MacWeatherMeasure.attributionInfo(for: skin), isLive: true)
        }) {
            return live
        }
        let snapshot = c.runtime.snapshot
        return SkinMenuFacts(items: snapshot.contextItems, name: ManageModel.metadataValue(snapshot.metadata, "Name"),
                             weather: (snapshot.usesWeather, nil), isLive: false)
    }

    /// Menu with only the skin's custom items (`!SkinCustomMenu`), nil when it has none.
    func customSkinMenu(for c: SkinWindowController, preparedItems: [ContextMenuItem]? = nil) -> NSMenu? {
        let items = preparedItems ?? menuFacts(for: c).items
        guard !items.isEmpty else { return nil }
        let menu = NSMenu()
        addCustomItems(items, for: c, to: menu)
        return menu
    }

    /// Per-skin menu (context menu on the skin and submenu in the status menu).
    /// When `state.developerMode` is off (unless `forceDeveloperItems` is set, e.g. Option-right-click or Debug),
    /// developer-facing entries (config path, multi-select, app/root-config flyouts, debug, external code editor,
    /// refresh and folder) are omitted and custom actions are placed directly at the top level so ordinary users see a
    /// single flat menu of widget actions, variants, window settings, manage, edit and unload.
    func skinMenu(for c: SkinWindowController, includeCustomItems: Bool, discoverLibrary: Bool = true,
                  prepared: SkinPreparedMenu? = nil, forceDeveloperItems: Bool = false) -> NSMenu {
        if discoverLibrary { discoverSkins() }
        let showDeveloper = forceDeveloperItems || state.developerMode
        let menu = NSMenu()
        menu.autoenablesItems = false
        AppTheme.apply(state.uiTheme, to: menu)
        let targets = skinMenuTargets(for: c.config)
        func allMatch<Value: Equatable>(_ key: KeyPath<SkinState, Value>, _ value: Value) -> Bool {
            !targets.isEmpty && targets.allSatisfy { $0.state[keyPath: key] == value }
        }
        func addSeparatorIfNeeded() {
            if let last = menu.items.last, !last.isSeparatorItem {
                menu.addItem(.separator())
            }
        }
        if showDeveloper {
            let configName = item(c.config, #selector(openSkinFolderAction(_:)))
            configName.representedObject = [c.config]
            menu.addItem(configName)
            let selected = item(L("Select skin"), #selector(selectSkinAction(_:)))
            selected.representedObject = [c.config]
            selected.state = skinSelection.contains(c.config) ? .on : .off
            menu.addItem(selected)
            menu.addItem(.separator())
        }
        // The compatibility notes from the skin's snapshot; the custom items and the weather credit read when
        // the menu opens (`menuFacts`), or from `prepared` when `!SkinMenu` already captured them on the executor.
        let snapshot = c.runtime.snapshot
        if includeCustomItems {
            let facts = prepared.map {
                SkinMenuFacts(items: $0.items, name: $0.name, weather: $0.weather, isLive: true)
            } ?? menuFacts(for: c)
            let custom = facts.items
            // "If more than 3 ContextTitleN options are given, 'Custom skin actions' becomes a submenu."
            // When Developer mode is off, place custom actions directly at the top level instead of nesting them.
            if showDeveloper && custom.count > 3 {
                let submenu = NSMenu()
                addCustomItems(custom, for: c, to: submenu)
                let holder = NSMenuItem(title: L("Custom Skin Actions"), action: nil, keyEquivalent: "")
                holder.submenu = submenu
                menu.addItem(holder)
            } else if !custom.isEmpty {
                addCustomItems(custom, for: c, to: menu, collapseSeparators: !showDeveloper)
            }
            // CC BY 4.0: every skin that shows MET Norway's forecasts credits them, whoever wrote it.
            let weatherItems = WeatherWiring.menuItems(for: facts.weather, target: self,
                                                       action: #selector(openWeatherSourceAction(_:)))
            if !showDeveloper && !weatherItems.isEmpty {
                addSeparatorIfNeeded()
            }
            for weather in weatherItems {
                menu.addItem(weather)
            }
            if showDeveloper {
                menu.addItem(.separator())
                let appMenu = NSMenu()
                appMenu.addItem(item(L("Manage"), #selector(manageAction)))
                appMenu.addItem(item(L("Debug"), #selector(debugAction)))
                appMenu.addItem(item(L("About"), #selector(aboutAction)))
                appMenu.addItem(.separator())
                appMenu.addItem(favoritesMenuItem())
                appMenu.addItem(item(L("Refresh All"), #selector(refreshAllAction)))
                let appItem = NSMenuItem(title: "Deskset", action: nil, keyEquivalent: "")
                appItem.submenu = appMenu
                menu.addItem(appItem)
                menu.addItem(.separator())
            } else {
                addSeparatorIfNeeded()
            }
        }

        if let entry = config(named: c.config), entry.files.count > 1 {
            let variants = NSMenu()
            for file in entry.files {
                let i = item(file, #selector(variantAction(_:)))
                i.representedObject = [c.config, file]
                i.state = file == c.file ? .on : .off
                variants.addItem(i)
            }
            let variantsItem = NSMenuItem(title: L("Variants"), action: nil, keyEquivalent: "")
            variantsItem.submenu = variants
            menu.addItem(variantsItem)
        }

        if showDeveloper, let root = rootConfigMenu(for: c.config) { menu.addItem(root) }

        let settings = NSMenu()
        settings.autoenablesItems = false
        let positionItem = NSMenuItem(title: L("Position"), action: nil, keyEquivalent: "")
        positionItem.submenu = skinPositionMenu(for: c)
        settings.addItem(positionItem)

        let zoom = NSMenuItem(title: L("Zoom"), action: nil, keyEquivalent: "")
        zoom.submenu = skinZoomMenu(for: c)
        zoom.isEnabled = !state.forceDefaultZoom
        settings.addItem(zoom)
        settings.addItem(.separator())

        let transparency = NSMenu()
        let commonAlpha = targets.first?.state.alphaValue
        for (index, choice) in ManageModel.transparencyChoices.enumerated() {
            let i = item(choice.title, #selector(transparencyAction(_:)))
            i.representedObject = [c.config, String(choice.alpha)]
            i.state = commonAlpha.map { allMatch(\.alphaValue, $0)
                && ManageModel.transparencyChoiceIndex(forAlpha: $0) == index } == true ? .on : .off
            transparency.addItem(i)
        }
        let transparencyItem = NSMenuItem(title: L("Transparency"), action: nil, keyEquivalent: "")
        transparencyItem.submenu = transparency
        settings.addItem(transparencyItem)

        let hover = NSMenu()
        for mode in SkinVisibility.HoverMode.allCases {
            let i = item(mode.title, #selector(hoverAction(_:)))
            i.representedObject = [c.config, String(mode.rawValue)]
            i.state = allMatch(\.onHover, mode.rawValue) ? .on : .off
            hover.addItem(i)
        }
        let hoverItem = NSMenuItem(title: L("On Hover"), action: nil, keyEquivalent: "")
        hoverItem.submenu = hover
        settings.addItem(hoverItem)
        settings.addItem(.separator())

        let anySelected = targets.contains(where: \.isSelected)
        let selectionDisabledFlags: Set<String> = ["draggable", "clickthrough", "keeponscreen"]
        let flags: [(String, String, KeyPath<SkinState, Bool>)] = [
            (L("Draggable"), "draggable", \.draggable), (L("Click Through"), "clickthrough", \.clickThrough),
            (L("Keep on Screen"), "keeponscreen", \.keepOnScreen), (L("Snap to Edges"), "snapedges", \.snapEdges),
            (L("Save Position"), "saveposition", \.savePosition)
        ]
        for (title, key, path) in flags {
            let i = item(title, #selector(toggleSettingAction(_:)))
            i.representedObject = [c.config, key]
            i.state = allMatch(path, true) ? .on : .off
            if anySelected && selectionDisabledFlags.contains(key) {
                i.isEnabled = false
            }
            settings.addItem(i)
        }
        let favorite = item(L("Favorite"), #selector(toggleFavoriteAction(_:)))
        favorite.representedObject = [c.config, c.file]
        favorite.state = isFavorite(config: c.config, file: c.file) ? .on : .off
        settings.addItem(favorite)
        let settingsItem = NSMenuItem(title: L("Settings"), action: nil, keyEquivalent: "")
        settingsItem.submenu = settings
        menu.addItem(settingsItem)

        let skinIssues = snapshot.issues
        if !skinIssues.isEmpty {
            menu.addItem(.separator())
            let issues = NSMenu()
            for issue in skinIssues.prefix(50) {
                issues.addItem(withTitle: issue, action: nil, keyEquivalent: "").isEnabled = false
            }
            let issuesItem = NSMenuItem(title: L("Compatibility Notes (%lld)", skinIssues.count), action: nil, keyEquivalent: "")
            issuesItem.submenu = issues
            menu.addItem(issuesItem)
        }

        menu.addItem(.separator())
        // Edit Skin… opens the Skin Studio (its Code view is the built-in code editor). A code editor app chosen in
        // Settings ▸ Editor gets an item of its own.
        var entries: [(String, Selector)] = [(L("Manage Skin…"), #selector(manageSkinAction(_:)))]
        if showDeveloper {
            entries.append((L("Debug Skin"), #selector(debugSkinAction(_:))))
        }
        entries.append((L("Edit Skin…"), #selector(inspectSkinAction(_:))))
        if showDeveloper {
            if case .external(let editor, _) = CodeEditorRouter.route(file: c.fileURL, line: nil,
                                                                      preferences: state.editor,
                                                                      locator: CodeEditorRouter.locator) {
                entries.append((L("Edit in %@", editor.name), #selector(editSkinAction(_:))))
            }
            entries += [(L("Refresh Skin"), #selector(refreshSkinAction(_:))),
                        (L("Open Skin Folder"), #selector(openSkinFolderAction(_:)))]
        }
        entries.append((L("Unload Skin"), #selector(unloadSkinAction(_:))))
        for (title, selector) in entries {
            let i = item(title, selector)
            i.representedObject = [c.config]
            menu.addItem(i)
            if selector == #selector(refreshSkinAction(_:)) {
                i.keyEquivalentModifierMask = []
                let focus = item(L("Focus Skin"), #selector(focusSkinAction(_:)))
                focus.isAlternate = true
                focus.keyEquivalentModifierMask = [.shift]
                focus.representedObject = FocusMenuAction(controller: c)
                focus.isEnabled = controller(for: c.config) === c && !c.isStopped
                menu.addItem(focus)
            }
        }
        return menu
    }

    private func skinMenuTargets(for config: String) -> [SkinWindowController] {
        let configs = skinSelection.contains(config) ? skinSelection.selectedConfigs : [config]
        return configs.compactMap { controller(for: $0) }.filter { !$0.isStopped }
    }

    private struct PositionMenuAction {
        weak var controller: SkinWindowController?
        let change: SkinPositionSettings.Change
        let appliesToSelection: Bool
        let screens: [WindowGeometry.Screen]
    }

    private struct FocusMenuAction {
        weak var controller: SkinWindowController?
    }

    /// Manage and the Position submenu use the same monitor choices and actions.
    func displayMonitorMenu(for controller: SkinWindowController, appliesToSelection: Bool = true) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        AppTheme.apply(state.uiTheme, to: menu)
        let targets = appliesToSelection ? skinMenuTargets(for: controller.config) : [controller]
        let canEdit = !targets.isEmpty && targets.allSatisfy { $0.isStarted && !$0.isStopped }
        let screens = EnvironmentStore.shared.currentScreens
        func add(_ title: String, change: SkinPositionSettings.Change, checked: (SkinState) -> Bool) {
            let choice = item(title, #selector(positionSettingAction(_:)))
            choice.representedObject = PositionMenuAction(controller: controller, change: change,
                appliesToSelection: appliesToSelection, screens: screens)
            choice.state = !targets.isEmpty && targets.allSatisfy { checked($0.state) } ? .on : .off
            choice.isEnabled = canEdit
            menu.addItem(choice)
        }
        add(L("Use default: Primary monitor"), change: .monitor(nil)) { state in
            WindowPosition.parse(state.windowX ?? "0", endLetter: "R")?.screen == nil
                && WindowPosition.parse(state.windowY ?? "0", endLetter: "B")?.screen == nil
        }
        menu.addItem(.separator())
        for monitor in 0...min(screens.count, 32) {
            let title: String
            if monitor == 0 { title = L("@0: Virtual screen") }
            else {
                let name = screens[monitor - 1].name
                title = "@\(monitor): " + (name.isEmpty ? L("Monitor %lld", monitor) : name)
            }
            add(title, change: .monitor(monitor)) { state in
                let x = WindowPosition.parse(state.windowX ?? "0", endLetter: "R")?.screen
                let y = WindowPosition.parse(state.windowY ?? "0", endLetter: "B")?.screen
                return (x ?? y) == monitor && (y ?? x) == monitor
            }
        }
        menu.addItem(.separator())
        add(L("Auto-select based on window position"), change: .automaticMonitor(
            !targets.allSatisfy { $0.state.autoSelectScreen })) { $0.autoSelectScreen }
        return menu
    }

    private func skinPositionMenu(for controller: SkinWindowController) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        AppTheme.apply(state.uiTheme, to: menu)
        let targets = skinMenuTargets(for: controller.config)
        let canEdit = !targets.isEmpty && targets.allSatisfy { $0.isStarted && !$0.isStopped }
        let display = NSMenuItem(title: L("Display monitor"), action: nil, keyEquivalent: "")
        display.submenu = displayMonitorMenu(for: controller)
        display.isEnabled = canEdit
        menu.addItem(display)
        menu.addItem(.separator())
        for (title, value) in ManageModel.positions {
            let choice = item(title, #selector(zPositionAction(_:)))
            choice.representedObject = [controller.config, String(value)]
            choice.state = targets.allSatisfy { $0.state.alwaysOnTop == value } ? .on : .off
            menu.addItem(choice)
        }
        menu.addItem(.separator())
        let options: [(String, Bool, SkinPositionSettings.Change)] = [
            (L("From right"), targets.allSatisfy {
                WindowPosition.parse($0.state.windowX ?? "0", endLetter: "R")?.fromEnd == true
            }, .fromRight(true)),
            (L("From bottom"), targets.allSatisfy {
                WindowPosition.parse($0.state.windowY ?? "0", endLetter: "B")?.fromEnd == true
            }, .fromBottom(true)),
            (L("X as percentage"), targets.allSatisfy {
                WindowPosition.parse($0.state.windowX ?? "0", endLetter: "R")?.percent == true
            }, .xAsPercentage(true)),
            (L("Y as percentage"), targets.allSatisfy {
                WindowPosition.parse($0.state.windowY ?? "0", endLetter: "B")?.percent == true
            }, .yAsPercentage(true)),
        ]
        for (title, checked, option) in options {
            let change: SkinPositionSettings.Change
            switch option {
            case .fromRight: change = .fromRight(!checked)
            case .fromBottom: change = .fromBottom(!checked)
            case .xAsPercentage: change = .xAsPercentage(!checked)
            default: change = .yAsPercentage(!checked)
            }
            let choice = item(title, #selector(positionSettingAction(_:)))
            choice.representedObject = PositionMenuAction(controller: controller, change: change,
                appliesToSelection: true, screens: EnvironmentStore.shared.currentScreens)
            choice.state = checked ? .on : .off
            choice.isEnabled = canEdit
            menu.addItem(choice)
        }
        return menu
    }

    @objc private func positionSettingAction(_ sender: NSMenuItem) {
        guard !isTerminating, let action = sender.representedObject as? PositionMenuAction,
              let controller = action.controller, controller.isStarted, !controller.isStopped,
              self.controller(for: controller.config) === controller else { return }
        let screens = EnvironmentStore.shared.currentScreens
        // A menu built before monitors changed must not select a different display under an old number.
        if case .monitor = action.change, action.screens != screens { return }
        let targets = action.appliesToSelection ? skinMenuTargets(for: controller.config) : [controller]
        guard !targets.isEmpty, targets.allSatisfy({ $0.isStarted && !$0.isStopped }) else { return }
        for target in targets {
            let hadSessionMove = sessionPositions[target.config.lowercased()] != nil
            let result = SkinPositionSettings.applying(action.change, to: target.state,
                position: target.topLeftPosition, size: target.window.frame.size, screens: screens,
                zoomFactor: target.windowZoomFactor)
            changeSettings(of: target) {
                $0.windowX = result.state.windowX
                $0.windowY = result.state.windowY
                $0.autoSelectScreen = result.state.autoSelectScreen
            }
            if let destination = result.destination {
                if target.state.savePosition || hadSessionMove {
                    target.moveTo(x: destination.x, y: destination.y, preservingPositionExpressions: true)
                } else {
                    target.placeWindow()
                }
            }
        }
        skinSettingsChanged()
    }

    private func skinZoomMenu(for controller: SkinWindowController) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        AppTheme.apply(state.uiTheme, to: menu)
        let targets = skinMenuTargets(for: controller.config)
        let allDefault = !targets.isEmpty && targets.allSatisfy { $0.zoomOverridePercent == nil }
        let values = targets.map { Int(($0.effectiveZoomFactor * 100).rounded()) }
        let common = values.first.flatMap { value in values.allSatisfy { $0 == value } ? value : nil }
        let current = allDefault ? nil : common
        let useDefault = item(L("Default"), #selector(skinZoomAction(_:)))
        useDefault.representedObject = [controller.config, "default"]
        useDefault.state = allDefault ? .on : .off
        useDefault.isEnabled = !state.forceDefaultZoom
        menu.addItem(useDefault)
        menu.addItem(.separator())
        let presets = Array(stride(from: 80, through: 150, by: 10))
        var percentages = presets
        if let current, !presets.contains(current) { percentages.append(current); percentages.sort() }
        for percent in percentages {
            let preset = presets.contains(percent)
            let choice = NSMenuItem(title: "\(percent)%", action: preset ? #selector(skinZoomAction(_:)) : nil,
                                    keyEquivalent: "")
            choice.target = preset ? self : nil
            choice.representedObject = [controller.config, String(percent)]
            choice.state = current == percent ? .on : .off
            choice.isEnabled = !state.forceDefaultZoom
            menu.addItem(choice)
        }
        return menu
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    private func args(_ sender: NSMenuItem) -> [String] { sender.representedObject as? [String] ?? [] }

    // MARK: Settings (shared by menus and the Manage window)

    func isFavorite(config: String, file: String) -> Bool {
        state.isFavorite(config: config, file: file)
    }

    func setFavorite(_ favorite: Bool, config: String, file: String) {
        guard let running = controller(for: config), !running.isStopped,
              running.file.caseInsensitiveCompare(file) == .orderedSame else { return }
        guard isFavorite(config: running.config, file: running.file) != favorite else { return }
        state.setFavorite(config: running.config, file: running.file, favorite: favorite)
        notifyChanged()
    }

    /// Updates a saved Favorite shortcut for any installed config/INI variant from the Widget Library card grid,
    /// whether or not that variant is currently loaded on the desktop.
    func setLibraryFavorite(_ favorite: Bool, config: String, file: String) {
        guard let entry = self.config(named: config),
              let matchedFile = entry.files.first(where: { $0.caseInsensitiveCompare(file) == .orderedSame }) else {
            return
        }
        guard isFavorite(config: entry.name, file: matchedFile) != favorite else { return }
        state.setFavorite(config: entry.name, file: matchedFile, favorite: favorite)
        notifyChanged()
    }

    @objc private func toggleFavoriteAction(_ sender: NSMenuItem) {
        let parts = args(sender)
        guard parts.count == 2 else { return }
        setFavorite(!isFavorite(config: parts[0], file: parts[1]), config: parts[0], file: parts[1])
    }

    @objc private func favoriteSkinAction(_ sender: NSMenuItem) {
        let parts = args(sender)
        guard parts.count == 2 else { return }
        discoverSkins()
        guard let entry = config(named: parts[0]),
              let file = entry.files.first(where: { $0.caseInsensitiveCompare(parts[1]) == .orderedSame }),
              isFavorite(config: entry.name, file: file) else { return }
        if controller(for: entry.name)?.file.caseInsensitiveCompare(file) == .orderedSame {
            deactivate(config: entry.name, fade: true)
        } else {
            activate(config: entry.name, file: file, fade: true)
        }
    }

    /// Changes a skin's window settings and applies them.
    func changeSettings(of c: SkinWindowController, animated: Bool = false, _ change: (inout SkinState) -> Void) {
        let before = c.state
        state.update(c.config, change)
        let after = c.state
        c.applyWindowSettings(animated: animated)
        if before.alwaysOnTop != after.alwaysOnTop || before.loadOrder != after.loadOrder {
            if presentsWindows && c.isShown { c.window.orderFrontRegardless() }
            restack()
        }
        // Bangs for `*` and skin groups go in load order.
        if before.loadOrder != after.loadOrder { publishDirectory() }
        if !before.keepOnScreen && after.keepOnScreen { c.windowMoved() }
        if !before.savePosition && after.savePosition { c.windowMoved() }
        else if before.savePosition && !after.savePosition {
            sessionPositions.removeValue(forKey: c.config.lowercased())
        }
        skinSettingsChanged()
    }

    /// A menu or Manage edit targets the selection when its skin belongs to that selection.
    func setSkinZoom(config: String, percent: Int?) {
        guard !isTerminating else { return }
        for controller in skinMenuTargets(for: config) { controller.requestZoom(percent: percent) }
    }

    /// Default zoom is global; each live runtime resolves it without losing the skin's own override.
    func setDefaultZoom(percent: Int?, force: Bool?) {
        guard !isTerminating else { return }
        state.setDefaultZoom(percent: percent, force: force)
        for controller in sortedControllers where !controller.isStopped { controller.refreshZoomSettings() }
        notifyChanged()
    }

    // MARK: Menu actions

    @objc private func selectSkinAction(_ sender: NSMenuItem) {
        guard let config = args(sender).first, let controller = controller(for: config) else { return }
        if skinSelection.contains(config) { skinSelection.clear() }
        else { skinSelection.toggle(controller) }
    }

    @objc private func skinZoomAction(_ sender: NSMenuItem) {
        let values = args(sender)
        guard values.count == 2 else { return }
        if values[1] == "default" { setSkinZoom(config: values[0], percent: nil) }
        else if let percent = Int(values[1]) { setSkinZoom(config: values[0], percent: percent) }
    }

    @objc private func toggleSkinAction(_ sender: NSMenuItem) {
        let a = args(sender)
        guard a.count == 2 else { return }
        if let running = controller(for: a[0]), running.file == a[1] {
            deactivate(config: a[0], fade: true)
        } else {
            activate(config: a[0], file: a[1], fade: true)
        }
    }

    @objc private func variantAction(_ sender: NSMenuItem) {
        let a = args(sender)
        guard a.count == 2 else { return }
        activate(config: a[0], file: a[1])
    }

    @objc private func rootConfigSkinAction(_ sender: NSMenuItem) {
        let values = args(sender)
        guard values.count == 2 else { return }
        activate(config: values[0], file: values[1], exactFile: true)
    }

    /// A chosen custom item: its action runs on the skin's executor, from `[Rainmeter]`.
    @objc func customContextAction(_ sender: NSMenuItem) {
        guard let entry = sender.representedObject as? CustomMenuAction else { return }
        defer { entry.session?.noteCustomActionSent() }
        guard let c = entry.controller, !c.isStopped, !entry.action.isEmpty else { return }
        c.runtime.send(.execute(entry.action, section: "Rainmeter"))
    }

    @objc private func zPositionAction(_ sender: NSMenuItem) {
        let a = args(sender)
        guard a.count == 2, let v = Int(a[1]) else { return }
        for c in skinMenuTargets(for: a[0]) { changeSettings(of: c) { $0.alwaysOnTop = v } }
    }

    @objc private func transparencyAction(_ sender: NSMenuItem) {
        let a = args(sender)
        guard a.count == 2, let v = Int(a[1]) else { return }
        for c in skinMenuTargets(for: a[0]) {
            c.clearFadedAlpha()
            changeSettings(of: c, animated: true) { $0.alphaValue = v }
        }
    }

    @objc private func hoverAction(_ sender: NSMenuItem) {
        let a = args(sender)
        guard a.count == 2, let v = Int(a[1]) else { return }
        for c in skinMenuTargets(for: a[0]) { changeSettings(of: c) { $0.onHover = v } }
    }

    @objc private func toggleSettingAction(_ sender: NSMenuItem) {
        let a = args(sender)
        guard a.count == 2 else { return }
        let key: WritableKeyPath<SkinState, Bool>
        switch a[1] {
        case "draggable": key = \.draggable
        case "clickthrough": key = \.clickThrough
        case "keeponscreen": key = \.keepOnScreen
        case "snapedges": key = \.snapEdges
        case "saveposition": key = \.savePosition
        default: return
        }
        let targets = skinMenuTargets(for: a[0])
        let value = !targets.allSatisfy { $0.state[keyPath: key] }
        for c in targets { changeSettings(of: c) { $0[keyPath: key] = value } }
    }

    @objc private func manageSkinAction(_ sender: NSMenuItem) {
        if let c = args(sender).first.flatMap(controller(for:)) {
            showManageWindow(selecting: c.config, file: c.file)
            manageWindow?.libraryModel.inspectorConfig = c.config
        }
    }

    @objc func debugSkinAction(_ sender: NSMenuItem) {
        if let c = args(sender).first.flatMap(controller(for:)) { showDebug(tab: .skins, config: c.config) }
    }

    @objc private func inspectSkinAction(_ sender: NSMenuItem) {
        if let c = args(sender).first.flatMap(controller(for:)) { showInspector(for: c) }
    }

    @objc private func refreshSkinAction(_ sender: NSMenuItem) {
        guard let config = args(sender).first else { return }
        let targets = skinMenuTargets(for: config)
        for c in targets { refresh(c) }
    }

    @objc private func focusSkinAction(_ sender: NSMenuItem) {
        guard let target = sender.representedObject as? FocusMenuAction, let controller = target.controller else { return }
        focusSkin(controller)
    }

    @objc private func editSkinAction(_ sender: NSMenuItem) {
        if let c = args(sender).first.flatMap(controller(for:)) { CodeEditorRouter.open(file: c.fileURL, app: self) }
    }

    @objc private func openSkinFolderAction(_ sender: NSMenuItem) {
        guard let config = args(sender).first else { return }
        let directory = SkinLibrary.directory(for: config, root: skinsDirectory)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return
        }
        openMenuURL(directory)
    }

    @objc private func unloadSkinAction(_ sender: NSMenuItem) {
        guard let config = args(sender).first else { return }
        let targets = skinMenuTargets(for: config)
        for c in targets { deactivate(c, fade: true) }
    }

    @objc func manageAction() { showManageWindow(selecting: nil, file: nil) }

    @objc func restartAction() { requestRestart() }

    @objc func refreshAllAction() { refreshAll(rescan: true) }

    @objc func installSkinAction() { installer.chooseAndInstall() }

    @objc func openSkinsFolderAction() {
        try? FileManager.default.createDirectory(at: skinsDirectory, withIntermediateDirectories: true)
        Workspace.reveal(skinsDirectory)
    }

    @objc func openLogAction() { showDebug(tab: .log) }

    @objc func debugAction() { showDebug(tab: .log) }

    @objc func toggleLaunchAtLoginAction() {
        LaunchAtLogin.toggle(app: self)
        notifyChanged()
    }

    @objc func aboutAction() { showAbout(tab: .version) }

    @objc private func helpAction() {
        guard let url = URL(string: "https://docs.rainmeter.net/") else { return }
        openMenuURL(url)
    }

    @objc func checkForUpdatesAction() { updates.checkManually() }

    @objc func showAvailableUpdateAction() { updates.showAvailableUpdate() }

    /// The skin menu's MET Norway credit: opens the data's source.
    @objc func openWeatherSourceAction(_ sender: NSMenuItem) {
        guard let text = sender.representedObject as? String, let url = URL(string: text) else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func quitAction() { NSApp.terminate(nil) }
}

/// A custom context menu item: the skin it belongs to (a refreshed or unloaded skin runs nothing) and its action.
final class CustomMenuAction: NSObject {
    weak var controller: SkinWindowController?
    let action: String
    var session: PopUpMenuSession?

    init(controller: SkinWindowController, action: String) {
        self.controller = controller
        self.action = action
    }
}

final class PopUpMenuSession {
    private var completion: (() -> Void)?
    private(set) var customActionSent = false
    var popUpReturned = false

    init(_ completion: (() -> Void)?) {
        self.completion = completion
    }

    func noteCustomActionSent() {
        customActionSent = true
        if popUpReturned { finish() }
    }

    func finish() {
        let done = completion
        completion = nil
        done?()
    }
}

/// Where the app runs its desktop skins: the `SkinThreading` default, read once at launch (`main.swift`). The shared
/// engine thread remains the default while the bounded worker pool is validated.
///
///     defaults write app.deskset.Deskset SkinThreading main     (or -SkinThreading main for one launch)
enum SkinThreading: String {
    /// Every skin on the main thread, as the app ran them before phase 2: for debugging.
    case main
    /// The desktop skins on one engine thread (the default); the Studio's own instances, dry runs and thumbnails stay
    /// on main.
    case engine
    /// A bounded worker pool, with periodic updates coalesced per worker and asynchronous bangs between skins.
    case pool

    static let defaultsKey = "SkinThreading"
    /// Without the key, or with an unknown value.
    static let appDefault = SkinThreading.engine

    /// The mode `defaults` asks for, and what to say about it in the log: an unknown value means the default.
    static func chosen(in defaults: UserDefaults) -> (mode: SkinThreading, note: String?) {
        guard let raw = defaults.object(forKey: defaultsKey) else { return (appDefault, nil) }
        let text = (raw as? String ?? "\(raw)").trimmingCharacters(in: .whitespaces)
        if let mode = SkinThreading(rawValue: text.lowercased()) {
            return (mode, mode == .main ? "Desktop skins run on the main thread (\(defaultsKey)=main)" : nil)
        }
        return (appDefault, "Unknown \(defaultsKey) value \"\(text)\" (main, engine or pool): desktop skins run on the "
                + "engine thread")
    }
}
