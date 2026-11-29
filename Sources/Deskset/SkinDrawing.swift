import AppKit
import DesksetCore
import DesksetDraw
import DesksetRender

// MARK: - Frames

/// An executor whose work runs on a run loop of its own: the frame producer draws at the end of that run loop's turns.
protocol SkinRunLoopExecutor: SkinExecutor {
    /// The run loop the executor's work runs on (nil before its thread has started).
    var runLoop: CFRunLoop? { get }
}

extension MainSkinExecutor: SkinRunLoopExecutor {
    var runLoop: CFRunLoop? { CFRunLoopGetMain() }
}

extension SkinThreadExecutor: SkinRunLoopExecutor {}

/// A skin's frames (docs/skin-threading.md §7.3, frame delivery E on bitmaps): on the skin's executor, whichever it is,
/// the producer draws the skin with `SkinBitmapDrawing` and presents the picture through its window's `ContentProvider`.
///
/// - The skin asks for a frame when it redraws (`setNeedsFrame`, from `SkinHost.skinNeedsDisplay`). The producer draws at
///   most once per turn of the executor's run loop, at its end: in an observer before the run loop waits (or leaves),
///   ordered before Core Animation's commit, which is where AppKit's display pass drew the view. A thread that never
///   waits also draws once a frame's time has passed since the skin asked.
/// - It draws at the backing scale, in the colour space and with the appearance of the window's facts
///   (`SkinWindowFacts`, which the main thread publishes whenever they change): what the view read from its window.
///   Another scale, colour space or appearance draws the frame again.
/// - It does not draw while the window cannot be seen: before it is shown, while it is ordered out (hidden by a bang,
///   never shown at all as in the headless self-tests, where AppKit never displayed the view either) or covered by
///   other windows. It draws one frame when the window can be seen again: when it is uncovered, if the skin redrew
///   meanwhile; when it is ordered in again, always, and before its occlusion state catches up (AppKit displayed the
///   view then).
/// - The first frame is drawn before the window is first shown (`drawFirstFrame`), whether it can be seen or not.
/// - Once the skin has closed (`stop`) nothing more is drawn: the window fades out with the last frame.
final class SkinFrameProducer {
    /// The pictures, with the ones kept of meters that did not change.
    let drawing = SkinBitmapDrawing()
    let provider: ContentProvider?
    /// The skin, as long as the runtime has it.
    private let skin: () -> Skin?
    private let workActivity: SkinWorkWatchdog.Activity?

    /// The skin redrew since the last frame (or the window's scale, colour space or appearance changed).
    private(set) var needsFrame = false
    /// When the skin asked for the frame it waits for (the monotonic clock).
    private var askedAt: TimeInterval = 0
    private var isStopped = false
    /// The turns of the executor's run loop it draws in (`SkinFrameTurn`), once started.
    private let turn = Guarded<SkinFrameTurn?>(nil)
    private var isStarted = false

    // From the window's facts.
    private(set) var scale: CGFloat = 2
    private(set) var space: CGColorSpace = SkinFrameProducer.sRGB
    private(set) var appearance = NSAppearance.Name.aqua.rawValue
    private var isOrderedIn = false
    private var isUnoccluded = false
    /// Ordered in since the last turn ended: seen before the occlusion state says so.
    private var justOrderedIn = false
    /// A frame was drawn in this turn (the first frame, right before the window is ordered in).
    private var drewThisTurn = false
    /// The frame presented was drawn for the window's showing (`drawFirstFrame`: the first frame, or one after the
    /// provider let go of what it showed), which has not come yet: when the window is ordered in and the skin has not
    /// redrawn since, it shows that frame (on a skin thread the window's facts come a turn or more after it).
    private var drawnForShowing = false
    /// What the provider was told last.
    private var toldVisible: Bool?
    /// The provider let go of what it showed (`releaseContents`): the window was ordered out for a while.
    private var contentsReleased = false
    /// Counts the times the window stopped being seen; a release scheduled for an earlier time does nothing.
    private var unseenGeneration = 0
    /// Where the producer runs (`start(on:)`): the release after `releaseDelay` is scheduled there.
    private weak var executor: SkinExecutor?
    /// Releases of the kept pictures, and of the provider's contents, since the start (tests).
    private(set) var releases = (pictures: 0, contents: 0)

    /// How long a window that cannot be seen keeps its kept pictures (and, ordered out, its frame): hidden by a bang,
    /// never shown, covered for a while. The next frame after that is drawn in full.
    static var releaseDelay: TimeInterval = 10

    /// Frames drawn and presented (tests).
    private(set) var framesDrawn = 0
    /// Turns that ended with a frame wanted but not drawn because the window could not be seen (tests).
    private(set) var framesSkipped = 0
    /// Seconds spent drawing frames, in all and the longest frame (tests and measurements; on the executor).
    private(set) var drawingTime: TimeInterval = 0
    private(set) var longestFrame: TimeInterval = 0
    /// What `FrameTimingLog` reports next: when each frame was presented, and the longest drawing, since the last report.
    private var timing = FrameTimingLog.Window()

    /// How long a turn may run before a frame asked for in it is drawn anyway (a thread that never waits).
    static let frameInterval: TimeInterval = 1.0 / 60
    /// Before Core Animation's commit (2000000), after the run loop's other work.
    static let observerOrder: CFIndex = 1_999_000
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    /// `provider` nil: a runtime without a window (tests), which draws nothing.
    init(provider: ContentProvider?, skin: @escaping () -> Skin?, workActivity: SkinWorkWatchdog.Activity? = nil) {
        self.provider = provider
        self.skin = skin
        self.workActivity = workActivity
    }

    deinit {
        turn.current?.remove(self)
    }

    /// Starts drawing at the end of `executor`'s turns, with the other producers of its run loop (`SkinFrameTurn`).
    /// Any thread.
    func start(on executor: SkinExecutor) {
        guard provider != nil, !isStarted else { return }
        isStarted = true
        self.executor = executor
        if let executor = executor as? SkinRunLoopExecutor, let loop = executor.runLoop {
            join(SkinFrameTurn.on(loop))
        } else {
            // Its work runs on its run loop: it joins that one's turns there.
            executor.async { [weak self] in self?.join(SkinFrameTurn.on(CFRunLoopGetCurrent())) }
        }
    }

    private func join(_ turn: SkinFrameTurn) {
        let joined = self.turn.access { current -> Bool in
            guard current == nil, !isStopped else { return false }
            current = turn
            return true
        }
        if joined { turn.add(self) }
    }

    /// The skin closed: no more frames.
    func stop() {
        isStopped = true
        needsFrame = false
        turn.access { current in
            current?.remove(self)
            current = nil
        }
    }

    /// Whether the window can be seen, as far as its facts tell.
    var canBeSeen: Bool { isOrderedIn && (isUnoccluded || justOrderedIn) }

    /// The skin redrew: a frame at the end of the turn, if the window can be seen then.
    func setNeedsFrame() {
        guard !isStopped else { return }
        if !needsFrame { askedAt = ProcessInfo.processInfo.systemUptime }
        needsFrame = true
    }

    /// The window's facts, as the runtime's window model took them.
    func take(_ facts: SkinWindowFacts?) {
        guard let facts, !isStopped else { return }
        var redraw = false
        if facts.scale != scale, facts.scale > 0, facts.scale.isFinite {
            scale = facts.scale
            provider?.setScale(scale)
            redraw = true
        }
        let space = facts.colorSpace ?? SkinFrameProducer.sRGB
        if space != self.space {
            self.space = space
            redraw = true
        }
        if facts.appearance != appearance {
            appearance = facts.appearance
            redraw = true
        }
        if facts.isOrderedIn && !isOrderedIn {
            justOrderedIn = true
            // AppKit displayed the view when its window was ordered in; not when the first frame, drawn for this
            // showing, is still what the skin looks like (drawn right now, or on an earlier turn of a skin thread).
            if contentsReleased || (!drewThisTurn && !(drawnForShowing && !needsFrame)) { redraw = true }
            drawnForShowing = false
        }
        isOrderedIn = facts.isOrderedIn
        isUnoccluded = facts.isVisible
        // Before the first frame there is nothing to draw again: the skin's first redraw asks for it.
        if redraw && framesDrawn > 0 { setNeedsFrame() }
        let seen = canBeSeen
        if seen != toldVisible {
            toldVisible = seen
            provider?.setVisible(seen)
            if !seen { scheduleRelease() }
        }
    }

    /// The window stopped being seen: after `releaseDelay`, if it still cannot be seen, the kept pictures go, and
    /// what the provider shows when the window is ordered out.
    private func scheduleRelease() {
        unseenGeneration += 1
        let generation = unseenGeneration
        executor?.async(after: SkinFrameProducer.releaseDelay) { [weak self] in
            guard let self, generation == self.unseenGeneration else { return }
            self.releaseUnseen()
        }
    }

    /// Lets go of what a window that cannot be seen does not need (tests call it at once).
    func releaseUnseen() {
        guard !isStopped, !canBeSeen else { return }
        if drawing.keepsPictures {
            drawing.releaseKept()
            releases.pictures += 1
        }
        if !isOrderedIn && framesDrawn > 0 && !contentsReleased, let provider {
            provider.releaseContents()
            contentsReleased = true
            releases.contents += 1
        }
    }

    /// The window is about to be shown for the first time: the first frame now, whether the window can be seen yet or
    /// not (nothing when a frame was presented already, unless the provider let go of it: then this frame, for the
    /// window shown again).
    func drawFirstFrame() {
        guard framesDrawn == 0 || contentsReleased, !isStopped else { return }
        let before = framesDrawn
        draw()
        if framesDrawn > before { drawnForShowing = true }
    }

    /// A turn of the executor's run loop ends (or, `beforeTimers`, the next one starts). The run-loop observer calls it
    /// (and the self-tests).
    func runLoopTurn(_ activity: CFRunLoopActivity) {
        guard !isStopped else { return }
        if activity == .beforeTimers {
            // A thread that has not waited for a frame's time.
            guard needsFrame, ProcessInfo.processInfo.systemUptime - askedAt >= SkinFrameProducer.frameInterval
            else { return }
            drawIfSeen()
            return
        }
        drawIfSeen()
        justOrderedIn = false
        drewThisTurn = false
    }

    private func drawIfSeen() {
        guard needsFrame else { return }
        guard canBeSeen else {
            framesSkipped += 1
            return
        }
        draw()
    }

    /// Draws the skin as it is now and presents it; a picture that cannot be made keeps the last one on screen.
    private func draw() {
        needsFrame = false
        guard let provider, let skin = skin() else { return }
        workActivity?.begin(.drawing)
        defer { workActivity?.end() }
        let size = SkinRuntime.scaledWindowSize(width: skin.width, height: skin.height,
                                               zoomFactor: skin.effectiveZoomFactor)
        let (scale, space, appearance, drawing) = (self.scale, self.space, self.appearance, self.drawing)
        let began = ProcessInfo.processInfo.systemUptime
        defer {
            let took = ProcessInfo.processInfo.systemUptime - began
            drawingTime += took
            longestFrame = max(longestFrame, took)
        }
        var picture: CGImage?
        // The drawing appearance AppKit set while the view drew.
        SkinFrameProducer.withAppearance(appearance) {
            picture = drawing.picture(of: skin, size: size, scale: scale, space: space, appearance: appearance)
        }
        guard let picture else { return }
        provider.present(SkinFrame(image: picture, scale: scale))
        framesDrawn += 1
        drewThisTurn = true
        drawnForShowing = false
        contentsReleased = false
        if FrameTimingLog.period > 0 {
            let now = ProcessInfo.processInfo.systemUptime
            timing.note(presentedAt: now, drawing: now - began)
            if let report = timing.report(at: now, every: FrameTimingLog.period) {
                Log.write("Frames: \(report)", source: skin.config)
            }
        }
    }

    /// Runs `body` with the appearance named `name` as the thread's drawing appearance.
    static func withAppearance(_ name: String, _ body: () -> Void) {
        guard let appearance = NSAppearance(named: NSAppearance.Name(rawValue: name)) else { return body() }
        appearance.performAsCurrentDrawingAppearance(body)
    }
}

/// The turns of one run loop in which its skins' frames are drawn (docs/skin-threading.md §7.3): one run-loop observer
/// (before waiting, on exit and before timers, order 1,999,000, common modes) lets every frame producer on that run loop
/// draw, in the order they joined, and the frames of the turn go to the render server in one Core Animation
/// transaction (`SkinFrameBatch`) instead of one each: skins with the same update interval wake together.
final class SkinFrameTurn {
    private static let turns = Guarded<[ObjectIdentifier: SkinFrameTurn]>([:])

    private let loop: CFRunLoop
    private var observer: CFRunLoopObserver?
    /// The producers, weakly, under the registry's lock.
    private var producers: [WeakProducer] = []

    private struct WeakProducer {
        weak var producer: SkinFrameProducer?
    }

    private init(loop: CFRunLoop) {
        self.loop = loop
    }

    /// The turns of `loop` (made with the first producer that joins them). Any thread.
    static func on(_ loop: CFRunLoop) -> SkinFrameTurn {
        turns.access { turns in
            if let turn = turns[ObjectIdentifier(loop)] { return turn }
            let turn = SkinFrameTurn(loop: loop)
            turns[ObjectIdentifier(loop)] = turn
            return turn
        }
    }

    /// Any thread.
    func add(_ producer: SkinFrameProducer) {
        SkinFrameTurn.turns.access { turns in
            producers.removeAll { $0.producer == nil }
            producers.append(WeakProducer(producer: producer))
            // Back in the registry when the last producer had left it meanwhile.
            turns[ObjectIdentifier(loop)] = self
            guard observer == nil else { return }
            let activities: CFRunLoopActivity = [.beforeTimers, .beforeWaiting, .exit]
            let observer = CFRunLoopObserverCreateWithHandler(nil, activities.rawValue, true,
                                                              SkinFrameProducer.observerOrder) { [weak self] _, activity in
                self?.run(activity)
            }
            self.observer = observer
            if let observer { CFRunLoopAddObserver(loop, observer, .commonModes) }
        }
    }

    /// Any thread. The last one to leave takes the observer with it.
    func remove(_ producer: SkinFrameProducer) {
        SkinFrameTurn.turns.access { turns in
            producers.removeAll { $0.producer == nil || $0.producer === producer }
            guard producers.isEmpty else { return }
            if let observer { CFRunLoopObserverInvalidate(observer) }
            observer = nil
            if turns[ObjectIdentifier(loop)] === self { turns[ObjectIdentifier(loop)] = nil }
        }
    }

    /// Producers in this run loop's turns (tests).
    var count: Int { SkinFrameTurn.turns.access { _ in producers.filter { $0.producer != nil }.count } }
    /// Turns that committed frames (tests, measurements).
    private let committedTurns = Guarded(0)
    var commits: Int { committedTurns.current }

    private func run(_ activity: CFRunLoopActivity) {
        let now = SkinFrameTurn.turns.access { _ in producers.compactMap(\.producer) }
        guard !now.isEmpty else { return }
        let committed = SkinFrameBatch.run {
            for producer in now { producer.runLoopTurn(activity) }
        }
        if committed { committedTurns.access { $0 += 1 } }
    }
}

/// `defaults write app.deskset.Deskset FrameTimingLog -int 10`: every 10 seconds, each skin that presented frames logs
/// how evenly they came (the time between two frames presented: median, 95th percentile and longest), how many there
/// were and its longest drawing. For measuring frame pacing (docs/skin-threading.md §15); read at launch, off by
/// default. A skin that presents no frame for a while logs nothing for that while; its next report counts the gap.
enum FrameTimingLog {
    static let defaultsKey = "FrameTimingLog"
    /// Seconds between two reports of a skin (0: off). Set at launch, before any skin loads.
    static var period: TimeInterval = 0

    static func configure(from defaults: UserDefaults) {
        let value = defaults.object(forKey: defaultsKey)
        let seconds = (value as? NSNumber)?.doubleValue ?? (value as? String).flatMap(Double.init) ?? 0
        period = seconds.isFinite && seconds > 0 ? seconds : 0
        if period > 0 { Log.write("Frame timing log on: every \(Int(period)) s") }
    }

    /// The Core Animation commits of skin frames since the last report (`SkinFrameBatch`), app-wide.
    private static let commits = Guarded<(count: Int, since: TimeInterval?)>((0, nil))

    /// A commit of skin frames: every `period` the app logs how many there were a second.
    static func noteCommit() {
        guard period > 0 else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let report = commits.access { c -> String? in
            c.count += 1
            guard let since = c.since else {
                c.since = now
                return nil
            }
            guard now - since >= period else { return nil }
            let text = String(format: "%d in %.1f s (%.1f a second)", c.count, now - since,
                              Double(c.count) / (now - since))
            c = (0, now)
            return text
        }
        if let report { Log.write("Frame commits: \(report)") }
    }

    /// The frames of one skin since its last report. On the skin's executor.
    struct Window {
        private var presented: [TimeInterval] = []
        private var longestDrawing: TimeInterval = 0
        private var since: TimeInterval?

        mutating func note(presentedAt time: TimeInterval, drawing: TimeInterval) {
            if since == nil { since = time }
            if presented.count < 4096 { presented.append(time) }
            longestDrawing = max(longestDrawing, drawing)
        }

        /// The report when `period` has passed since the window began, and a new window from the last frame on.
        mutating func report(at now: TimeInterval, every period: TimeInterval) -> String? {
            guard let since, now - since >= period, presented.count >= 2 else { return nil }
            let gaps = zip(presented.dropFirst(), presented).map { ($0 - $1) * 1000 }.sorted()
            func at(_ q: Double) -> Double { gaps[min(gaps.count - 1, Int((Double(gaps.count - 1) * q).rounded()))] }
            let text = String(format: "%d in %.1f s; between frames p50 %.1f ms, p95 %.1f ms, longest %.1f ms; "
                              + "longest drawing %.1f ms", gaps.count, now - since, at(0.5), at(0.95),
                              gaps.last ?? 0, longestDrawing * 1000)
            let last = presented.last ?? now
            presented = [last]
            longestDrawing = 0
            self.since = last
            return text
        }
    }
}
