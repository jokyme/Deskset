import AppKit
import DesksetCore
import DesksetRender

// What crosses between a skin's two halves (docs/skin-threading.md §5.4): messages from the main thread (or another
// skin) to the runtime, which owns the `Skin` on its executor, and requests from the runtime to the main thread, which
// owns the window. Delivery:
// - `SkinRuntime.send` runs a message at once when the sender is on the runtime's executor, and hands back what the
//   skin answered; otherwise it queues it there, first in, first out (a hover or the window facts that follow the same
//   kind still waiting take its place).
// - `SkinRuntime.request` applies a request at once on the main thread; from any other thread it queues it with
//   `DispatchQueue.main.async`, the queue of `AppController.later`, so requests keep their order.
// Every skin of the app runs on the main executor so far, so all of it happens inline and in the same order as before.
// Bangs for other skins go straight to their runtimes (`SkinDirectory`), under the same rule.

/// A message to a skin's runtime: input, actions, the window's facts and the skin's life.
enum SkinMessage {
    // MARK: Input

    /// A mouse action at a skin point (`Skin.mouseEvent`). The answer: whether it was handled.
    case mouse(MouseEventKind, x: Double, y: Double)
    /// A press whose release is not a click (the skin was dragged): a pressed Button goes back (`Skin.cancelMousePress`).
    case pressCancelled
    /// One wheel notch: `Plugin=Mouse` measures first (`Skin.pointerEvent`), then the mouse action. The answer: whether
    /// the action was handled.
    case scroll(MouseEventKind, x: Double, y: Double)
    /// Pointer input over the skin's window for `Plugin=Mouse` measures (`Skin.pointerEvent`).
    case pointer(PointerEvent, x: Double, y: Double)
    /// Pointer input elsewhere on the screen for `Plugin=Slider` measures (`Skin.outsidePointerEvent`).
    case outsidePointer(PointerEvent, x: Double, y: Double)
    /// Completed release from `!Mouse:StartCapture` overlay (`Skin.completeMouseCapture`).
    case completeMouseCapture(measureName: String, button: MouseButton,
                              skinX: Double, skinY: Double, screenX: Double, screenY: Double)
    /// Cancels active `!Mouse:StartCapture` (`Skin.cancelMouseCapture`).
    case cancelMouseCapture(measureName: String?)
    /// The pointer moved over the skin (`Skin.mouseMoved`).
    case hover(x: Double, y: Double)
    /// The pointer left the skin (`Skin.mouseExited`).
    case exited
    /// The skin's window became key or stopped being key (`Skin.focusChanged`).
    case focus(Bool)
    /// File drag-and-drop over the skin's window (`Skin.fileDragEvent`).
    case fileDrag(Skin.FileDragPhase, files: [String], x: Double, y: Double)
    /// Keyboard input for the focused `TextEditMeter` (`Skin.keyEvent`).
    case key(TextEditMeter.KeyInput)
    /// A text selection starts with the Shift state of the press, then follows the captured pointer outside the meter.
    case textEditMouseDown(x: Double, y: Double, extending: Bool)
    case textEditSelection(Skin.TextEditSelectionPhase, x: Double, y: Double)
    /// Clipboard strings cross the executor boundary; only the view touches AppKit's pasteboard.
    case textEditClipboard(cut: Bool, reply: (String?) -> Void)
    case textEditPaste(String)
    case textEditPastePending(SkinTextClipboardRead)
    case textEditPasteResolved(SkinTextClipboardRead, String?)

    // MARK: Actions

    /// A bang another skin sent (by name, `*` or its skin group; a bang the app passes on for it): a window bang goes
    /// to the window model, any other to the skin (`Skin.performSent`). `hops`: how many skins it passed through; the
    /// runtime's own bangs for other skins count from there.
    case bang(Bang, from: String, hops: Int)
    /// An action run for the person from a section (by name): a context menu item (`Skin.executeInput`).
    case execute(String, section: String?)
    /// An action the widget runs on its own behalf, not as input another instance should follow (`Skin.execute`): the
    /// Studio's Interact running what its own instance held back.
    case run(String)
    /// Reads this skin's menu facts in FIFO order for another skin's `!SkinMenu` / `!SkinCustomMenu`, then requests UI.
    case prepareMenu(HostBang)
    /// Resumes an action chain that suspended for an asynchronous host bang (`HostBangCompletion`).
    case hostBangCompleted(id: Int)

    // MARK: The Studio

    /// Option and variable values shown without writing them (`Skin.previewVariables`, then `Skin.preview`).
    case preview(sections: [(section: String, values: [String: String])], variables: [String: String])
    /// Previews end (`Skin.endPreview`).
    case endPreview
    /// Where the skin tells of the input it took (`Skin.inputMirror`; nil: nowhere).
    case mirrorInput(((SkinInput) -> Void)?)
    /// A step of the Studio as a patch of the running skin (`Skin.patch(sources:)`), from the text `sources` gives:
    /// `done` hears what it did and how long it took (milliseconds), on the skin's executor. A closed skin answers that
    /// it must be loaded again.
    case patch(SourceProvider, done: (SkinPatchResult, Double) -> Void)

    // MARK: The window

    /// What the main thread did with the window (`SkinWindowModel.take`). A later one waiting behind takes its place.
    case windowFacts(SkinWindowFacts)
    /// A UI zoom request; completion returns to the main thread after its window changes have been applied.
    case setZoom(percent: Int?, completion: (() -> Void)?)

    // MARK: Life

    /// Loads the skin and starts it (`SkinRuntime.start(_:)`): its fonts, the window defaults of a first load (then
    /// `.loaded`), the counter of the skin it replaces, the first update, the update clock and, when the window is to be
    /// shown, the first frame (then `.started`); `.failed` when the skin cannot be loaded.
    case load(SkinLoadOrder)
    /// The first update, then the update clock (a skin loaded at once: `SkinWindowController.start(fadeIn:)`).
    case start
    /// An update now (`!UpdateGroup`), with the hops of the bang that asked for it.
    case update(hops: Int)
    /// `Skin.redraw` (`!RedrawGroup`).
    case redraw
    /// Sleep, screens asleep, the session switched away: the update clock stops.
    case pause
    /// The clock starts again; `updateNow`: with an update at once (not for `Update=-1` skins).
    case resume(updateNow: Bool)
    /// The Mac woke from sleep (`Skin.systemDidWake`), then an update (and the clock again when it was paused).
    case wake
    /// Fonts were registered or removed: text is measured again (`Skin.fontsDidChange`).
    case fontsChanged
    /// The appearance or a regional setting changed (`Skin.appearanceDidChange`).
    case appearanceChanged
    /// Display metrics changed (`Skin.displayMetricsDidChange`).
    case displayMetricsChanged
    /// The update clock stops and the skin closes (`Skin.close`: OnCloseAction), then reports `.closed` with `ticket`
    /// (a reload the Studio asked for, which this close is part of). The window fades out when `fadeOut`.
    case close(fadeOut: Bool, ticket: SkinReloadTicket? = nil)

    // MARK: Window companions

    /// What the person typed into InputText's box `id` (nil: they dismissed it): the measure's answer runs here.
    case inputTextAnswered(id: Int, text: String?)
    /// A file-trash confirmation completed on the main thread; its callback runs here, once.
    case fileTrashAnswered(id: Int, confirmed: Bool)
    /// The window's moves stopped for watch `id` (`SkinCompanionRequest.followWindow`): its measure hears it here.
    case windowSettled(id: Int)

    // MARK: Frames

    /// The window is about to be shown: its first frame now, if no frame was presented yet (`SkinFrameProducer`).
    case firstFrame
    /// The window wants its frame again at the end of the turn (its content went to a new panel).
    case frameWanted
}

/// Menu items and attribution captured on the target skin's executor when `!SkinMenu` or `!SkinCustomMenu` ran, so
/// later bangs or updates cannot overwrite what the menu shows.
struct SkinPreparedMenu {
    var runtimeID: ObjectIdentifier
    var items: [ContextMenuItem]
    var name: String?
    var weather: (uses: Bool, updated: String?)
}

/// Delivers completion of an asynchronous `HostBang` back to the originating `SkinRuntime` at most once, including when
/// a request is dropped before reaching a live window.
final class HostBangCompletion {
    private let lock = NSLock()
    private weak var runtime: SkinRuntime?
    private var id: Int?

    init(runtime: SkinRuntime, id: Int) {
        self.runtime = runtime
        self.id = id
    }

    func complete() {
        lock.lock()
        guard let id = self.id else {
            lock.unlock()
            return
        }
        self.id = nil
        let target = runtime
        lock.unlock()
        target?.send(.hostBangCompleted(id: id))
    }

    deinit {
        complete()
    }
}

/// A bang the engine left to its host (`SkinHost.skin(_:handle:)`), as the runtime hands it to the main thread.
struct HostBang {
    var bang: Bang
    /// The hops of the work that sent it.
    var hops: Int
    /// Sent while the skin's OnCloseAction runs.
    var whileClosing: Bool
    /// Menu facts captured on the target skin's executor for `!SkinMenu` / `!SkinCustomMenu`.
    var preparedMenu: SkinPreparedMenu? = nil
    /// Resumes the originating skin's suspended action once the main thread has finished carrying out the bang.
    var completion: HostBangCompletion? = nil

    func complete() {
        completion?.complete()
    }
}

/// What `SkinMessage.load` needs from the main thread: the config's window settings as the app has them, and what
/// kind of load it is.
struct SkinLoadOrder {
    /// The config's window settings (`AppState`): on a first load the skin's Default… options go on top of them.
    var state: SkinState
    /// No settings were saved for the config before: the skin's `Default…` options in `[Rainmeter]` seed them.
    var firstLoad: Bool
    /// The runtime of the skin this one replaces (a refresh): the Calc `Counter` goes on from the snapshot it published
    /// when it closed.
    var continuing: SkinRuntime?
    /// The app shows windows (not headless): then the first frame is drawn before `.started`, unless the skin starts
    /// hidden.
    var presentsWindows: Bool
    /// The app's skins are paused (sleep, locked screens): the skin loads and makes its first update, but its clock
    /// waits for a resume.
    var paused: Bool
    /// A reload the Studio asked for, which this load is part of: it comes back with `.started` or `.failed`.
    var ticket: SkinReloadTicket? = nil
    /// Initial saved/session position and the main thread's cascade inputs, for a first positioning bang.
    var placement: SkinPlacementContext? = nil
}

/// A reload of a widget that the Studio's editing session asked for (docs/skin-threading.md §8.5). It rides on the
/// reload: in the load order of the new copy and in the close of the old one, whose runtimes report it back
/// (`.started(ticket)` or `.failed(ticket)`, `.closed(ticket)`) whenever their work gets there. So the session knows the
/// copy that starts, and what the widget writes to its files meanwhile, as its own, however late and in whatever order
/// the reports come in.
struct SkinReloadTicket: Hashable, CustomStringConvertible {
    let id: Int

    /// Main thread.
    private static var last = 0

    /// A new ticket (main thread).
    static func next() -> SkinReloadTicket {
        last += 1
        return SkinReloadTicket(id: last)
    }

    var description: String { "reload #\(id)" }
}

/// What happened to a copy of a widget in a reload the Studio asked for (`SkinReloadTicket`), as the app tells the
/// widget's editing session (`AppController.studioReload`). Main thread.
enum SkinReloadEvent: Equatable {
    /// The old copy was sent `.close` with the ticket: its `.closed` is to come.
    case closing
    /// The old copy's OnCloseAction has run.
    case closed
    /// The new copy was made and sent `.load` with the ticket: its `.started` or `.failed` is to come.
    case loading
    /// The new copy made its first update (OnRefreshAction has run), and its window was placed and shown.
    case started
    /// The new copy could not be loaded.
    case failed
    /// The new copy was stopped before it started (a later reload replaced it, or it was unloaded): it will not report.
    case abandoned
}

/// What a runtime reports once its skin loaded, before its first update (`SkinRequest.loaded`).
struct SkinLoadReport {
    /// The skin's `Default…` window options (`SkinSettings.windowDefaults`), read on a first load; empty otherwise. The
    /// runtime seeded its window model with them already.
    var windowDefaults: [String: String]
    /// The skin registered fonts of its own (`@Resources/Fonts`): skins laid out before are measured again.
    var registeredFonts: Bool
    /// The compatibility notes loading found.
    var issues: [String]
}

/// What a runtime reports once its skin made its first update (`SkinRequest.started`).
struct SkinStartReport {
    /// The window size for the skin's size after its first update (points).
    var size: CGSize
    /// `[Metadata]`.
    var metadata: [String: String]
    /// The reload the load order carried (`SkinLoadOrder.ticket`).
    var ticket: SkinReloadTicket? = nil
}

/// A request from a runtime to the main thread. Applied in the order the runtime made them.
enum SkinRequest {
    /// The skin loaded (`SkinMessage.load`): the main thread saves a first load's Default… settings, StartHidden and
    /// the window settings apply, before the window is placed.
    case loaded(SkinLoadReport)
    /// The skin made its first update: the main thread places and shows the window.
    case started(SkinStartReport)
    /// The skin could not be loaded (the error, as text): the main thread unloads it. With the load order's ticket.
    case failed(String, ticket: SkinReloadTicket? = nil)
    /// The skin closed (`SkinMessage.close`): OnCloseAction has run. With the close's ticket.
    case closed(SkinReloadTicket? = nil)
    /// The skin's size changed: the window follows (points; the top-left corner stays). Its frames go to the content
    /// provider from the skin's executor.
    case resize(CGSize, zoomFactor: Double)
    /// Acknowledges a UI zoom request after preceding resize and setting requests.
    case zoomCompleted((() -> Void)?)
    /// Where the glass goes now (`MacGlass`), back to front, in skin points.
    case glass([GlassRegion])
    /// One of the skin's own window changes (position, Z position, transparency, the window flags, !Show / !Hide), made
    /// in its window model already (`SkinWindowModel`): the main thread does the same to `AppState` and the panel.
    case window(SkinWindowChange)
    /// Lua `SKIN:FadeWindow(from, to)` (0…255).
    case fadeWindow(from: Int, to: Int)
    /// Bangs that load, unload or refresh skins, or quit (they run on a later turn, `AppController.later`).
    case lifecycle(HostBang)
    /// Menus and windows: !SkinMenu, !SkinCustomMenu, !TrayMenu, !Manage, !About, !EditSkin.
    case ui(HostBang)
    /// The system: the clipboard, the desktop picture, sounds. Paths are absolute already.
    case system(HostBang)
    /// `["https://…"]`, `["file.txt"]`, `["App.app" "file"]`.
    case open(SkinExecutePlan, whileClosing: Bool = false)
    /// A bang for another config that the skin could not hand to it itself (`SkinDirectory`): the config is loading
    /// (it follows the load), or not running. `*`: every other running skin (a runtime without a directory). With the
    /// sender's hops.
    case forward(Bang, toConfig: String, hops: Int, whileClosing: Bool = false)
    /// A window companion: FrostedGlass's backdrop, InputText's box (`SkinWindowCompanions`).
    case companion(SkinCompanionRequest)
    /// The skin published a snapshot in which something the main thread acts on changed (`SkinSnapshotChanges`): the
    /// tooltip areas, the compatibility notes, what it wants of the mouse outside its window… Posted only then.
    case snapshotChanged(SkinSnapshotChanges)
    /// `!Mouse:StartCapture` / `!Mouse:StopCapture` desktop overlay request changed.
    case mouseCapture(MouseCaptureRequest?)

    /// Requests produced by OnCloseAction can finish while the old desktop is closing.
    var isClosingAction: Bool {
        switch self {
        case .lifecycle(let host), .ui(let host), .system(let host): return host.whileClosing
        case .window(let change): return change.whileClosing
        case .forward(_, _, _, let whileClosing): return whileClosing
        case .open(_, let whileClosing): return whileClosing
        case .mouseCapture: return false
        default: return false
        }
    }

    /// Releases any suspended action waiting on a host bang when a request is dropped.
    func cancelCompletion() {
        switch self {
        case .lifecycle(let host), .ui(let host), .system(let host): host.complete()
        default: break
        }
    }
}

/// What a window companion on the main thread is asked to do, with the values it needs (`SkinWindowCompanions`).
enum SkinCompanionRequest {
    /// FrostedGlass's backdrop behind the window, in `style`, for the measure `owner` (nil: that measure let go of it).
    case frostedGlass(owner: Int, style: FrostedGlassStyle?)
    /// InputText's box `id` over the window, for a skin of `skinSize` logical points at `zoomFactor`; its answer
    /// comes back as `SkinMessage.inputTextAnswered`.
    case showInputText(id: Int, settings: InputTextSettings, skinSize: CGSize, zoomFactor: Double)
    /// The box `id` closes without an answer (its measure went, or asked again).
    case cancelInputText(id: Int)
    /// Confirm moving these dropped files to the Trash. The answer is `SkinMessage.fileTrashAnswered`.
    case confirmFileTrash(id: Int, paths: [String])
    /// The window's moves, changes of screen and of the displays' arrangement are followed for watch `id`
    /// (`WindowMoveWatch`, Chameleon's `CropDesktop=Skin`): once they stop, `SkinMessage.windowSettled` comes back.
    case followWindow(id: Int)
    /// Watch `id` ends (its measure closed).
    case stopFollowingWindow(id: Int)
}

/// The main-thread side of a runtime: the skin's window (`SkinWindowController`), or a self-test's stand-in.
protocol SkinRuntimeWindow: AnyObject {
    /// Applies a request (main thread).
    func apply(_ request: SkinRequest, from runtime: SkinRuntime)
    /// Runs `body`, in which the skin's window bangs are applied, as one batch: the windows are stacked again and the
    /// app hears of changed settings once, at the end (main thread).
    func batchingWindowChanges(_ body: () -> Void)
    /// Debug builds: the environment the live window gives now, which the window model's must equal while the skin runs
    /// on the main executor (nil: nothing to compare, as while a skin's move waits for a drag to end). Main thread.
    func liveEnvironment(for skin: Skin) -> SkinEnvironment?
    /// Debug builds: whether the live window takes the pointer, which the published facts must say (nil: nothing to
    /// compare). Main thread.
    var liveTakesPointer: Bool? { get }
}
