import AppKit
import DesksetCore
import DesksetDraw

// Where a skin's frames go on screen (docs/skin-threading.md §7.3, §15 "Phase 2: plan"). The skin's runtime draws each
// frame on its executor (`SkinFrameProducer`) and hands it to its window's content provider, the seam between the two
// halves of a running skin. The first provider is `LayerContentProvider`, a layer of the skin's own inside `SkinView`;
// a later, layer-based runtime replaces it, so nothing outside a provider touches what it shows.

/// One finished picture of a skin.
public struct SkinFrame {
    /// The picture, top row first, in the window's colour space: `size` × `scale` pixels.
    public let image: CGImage
    /// The points the picture covers from the window's top-left corner: its pixels over `scale`, so that it is never
    /// stretched (a skin of 100.3 points at 2× is a picture of 201 pixels, 100.5 points).
    public let size: CGSize
    /// Pixels per point: the window's backing scale factor when the frame was drawn.
    public let scale: CGFloat

    public init(image: CGImage, scale: CGFloat) {
        self.image = image
        self.scale = scale
        size = CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
    }
}

/// What a skin's window shows of it. The frame producer calls `present`, `setVisible` and `setScale` on the skin's
/// executor, one at a time; `teardown` comes from the main thread once the window has closed, and may meet a frame
/// under way: a provider is safe for that.
public protocol ContentProvider: AnyObject {
    /// Shows `frame` from the window's top-left corner, at once and without animation, in place of the one before.
    func present(_ frame: SkinFrame)
    /// Whether the window can be seen now: shown, not covered, not hidden by a bang. The producer draws no frames while
    /// it cannot, and one when it can again.
    func setVisible(_ visible: Bool)
    /// The window's backing scale factor changed (it moved to another display). The next frame is drawn at it.
    func setScale(_ scale: CGFloat)
    /// The window has closed: nothing more is shown, and what was shown is let go of. Later calls do nothing.
    func teardown()
    /// The window has been ordered out for a while: what the provider shows may be let go of. The producer presents a
    /// frame before the window is shown again. Optional: a provider that keeps nothing worth letting go of ignores it.
    func releaseContents()
}

public extension ContentProvider {
    func releaseContents() {}
}

/// Frame delivery E on bitmaps (docs/skin-threading.md §7.3): the frame becomes the contents of a layer the skin owns,
/// `contentLayer`, a sublayer of `SkinView`'s layer. The view's own layer is AppKit's and shows nothing itself.
///
/// - The layer is anchored at the view's top-left corner (the view is flipped) and has no implicit animations.
/// - Its bounds are always the size of the frame it shows, set in the same transaction as the frame, so a frame is
///   never stretched. For as long as the window has not followed a new size yet it clips the frame, or leaves a
///   transparent margin.
/// - Every change is an explicit transaction with actions disabled. The frames of one turn of the executor's run loop
///   go together, in one transaction committed at the end of the turn (`SkinFrameTurn`, `SkinFrameBatch`); off the main
///   thread it is flushed at once.
/// - Clicks on its fully transparent pixels go through to what is below the window, as on a view's own layer
///   (`hitTestByAlpha`).
/// - Nothing outside this class touches `contentLayer`.
public final class LayerContentProvider: ContentProvider {
    /// Guards the layer and the state below: `teardown` comes from the main thread, frames from the skin's executor.
    private let lock = NSLock()
    private let contentLayer = CALayer()
    private var isTornDown = false
    private var visible = false
    private var scale: CGFloat = 0
    private var presented = 0

    /// Main thread: the content layer goes into `view`'s layer, which the view makes (and keeps: AppKit keeps a layer the
    /// view asked for when the view moves to another window, as when a skin's panel is replaced).
    public init(in view: NSView) {
        view.wantsLayer = true
        let layer = contentLayer
        layer.name = "Deskset skin content"
        layer.anchorPoint = .zero
        layer.position = .zero
        layer.bounds = .zero
        layer.isOpaque = false
        layer.actions = LayerContentProvider.noActions
        LayerContentProvider.hitTestByAlpha(layer)
        if let host = view.layer {
            // The bounds are always the frame's, so the gravity never scales anything; it only says which corner the
            // picture would stay in otherwise: the top-left one, which is `bottomLeft` in a flipped layer tree.
            layer.contentsGravity = host.contentsAreFlipped() ? .bottomLeft : .topLeft
            host.addSublayer(layer)
        }
    }

    /// The window server finds which window a click is for by its layers: the layers AppKit makes for views by the alpha
    /// of their contents, so that a click on a fully transparent pixel goes to the window below (the desktop icons under
    /// a skin), and any other layer as a solid rectangle. The property that says so is private (AppKit sets it on its
    /// views' layers): set where it exists. Without it the content layer caught every click in the skin's rectangle.
    private static let alphaHitTestKey = "hitTestsContentsAlphaChannel"

    private static func hitTestByAlpha(_ layer: CALayer) {
        guard layer.responds(to: NSSelectorFromString("setHitTestsContentsAlphaChannel:")) else { return }
        layer.setValue(true, forKey: alphaHitTestKey)
    }

    /// Whether clicks on `layer` are found by the alpha of its contents (`hitTestByAlpha`).
    public static func isHitTestedByAlpha(_ layer: CALayer) -> Bool {
        guard layer.responds(to: NSSelectorFromString(alphaHitTestKey)) else { return false }
        return (layer.value(forKey: alphaHitTestKey) as? Bool) == true
    }

    /// Every property the provider changes, without an implicit animation (the transactions disable them too).
    private static let noActions: [String: CAAction] = [
        "contents": NSNull(), "bounds": NSNull(), "position": NSNull(), "contentsScale": NSNull(),
        "hidden": NSNull(), "onOrderIn": NSNull(), "onOrderOut": NSNull(), "sublayers": NSNull(),
    ]

    public func present(_ frame: SkinFrame) {
        lock.lock()
        defer { lock.unlock() }
        guard !isTornDown else { return }
        transaction {
            contentLayer.bounds = CGRect(origin: .zero, size: frame.size)
            contentLayer.contentsScale = frame.scale
            contentLayer.contents = frame.image
        }
        presented += 1
    }

    public func setVisible(_ visible: Bool) {
        lock.lock()
        defer { lock.unlock() }
        self.visible = visible
    }

    /// The layer's `contentsScale` changes with the next frame, drawn at the new scale: changed now, it would show the
    /// frame on screen at another size until then.
    public func setScale(_ scale: CGFloat) {
        lock.lock()
        defer { lock.unlock() }
        self.scale = scale
    }

    /// Lets go of the picture (the window is ordered out); the next `present` shows one again.
    public func releaseContents() {
        lock.lock()
        defer { lock.unlock() }
        guard !isTornDown else { return }
        transaction { contentLayer.contents = nil }
    }

    public func teardown() {
        lock.lock()
        defer { lock.unlock() }
        guard !isTornDown else { return }
        isTornDown = true
        transaction {
            contentLayer.contents = nil
            contentLayer.removeFromSuperlayer()
        }
    }

    public var presentedCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return presented
    }

    /// An explicit transaction with actions disabled (docs/skin-threading.md §7.3, rule 2). Inside a turn of frames it
    /// goes with the turn's one transaction (`SkinFrameBatch`); otherwise it is committed now, and flushed at once off
    /// the main thread.
    private func transaction(_ body: () -> Void) {
        let batched = SkinFrameBatch.join()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
        if !batched { SkinFrameBatch.committed() }
    }

    // MARK: What the self-tests read

    /// What the layer shows now: its picture, bounds, scale, where it sits in its superlayer and which layer that is, and
    /// whether clicks on its transparent pixels go through.
    package struct Shown {
        package var image: CGImage?
        package var bounds: CGRect
        package var scale: CGFloat
        package var position: CGPoint
        package var anchorPoint: CGPoint
        package weak var superlayer: CALayer?
        package var isAttached: Bool
        package var isHitTestedByAlpha: Bool
    }

    package var shown: Shown {
        lock.lock()
        defer { lock.unlock() }
        let layer = contentLayer
        let contents = layer.contents
        let image = contents.flatMap { CFGetTypeID($0 as CFTypeRef) == CGImage.typeID ? ($0 as! CGImage) : nil }
        return Shown(image: image, bounds: layer.bounds, scale: layer.contentsScale, position: layer.position,
                     anchorPoint: layer.anchorPoint, superlayer: layer.superlayer, isAttached: layer.superlayer != nil,
                     isHitTestedByAlpha: LayerContentProvider.isHitTestedByAlpha(layer))
    }

    /// Frames presented, what the provider was last told, and whether it was torn down.
    package var state: (presented: Int, visible: Bool, scale: CGFloat, tornDown: Bool) {
        lock.lock()
        defer { lock.unlock() }
        return (presented, visible, scale, isTornDown)
    }

    /// Whether `layer` is the content layer (tests: the view's layer has no other sublayer).
    package func isContentLayer(_ layer: CALayer) -> Bool { layer === contentLayer }
}

/// The Core Animation transaction a turn's frames go in (`SkinFrameTurn`): opened by the first frame presented in it,
/// committed once when the turn's producers are done (and flushed off the main thread, where no run loop observer of
/// Core Animation's commits it). A frame presented outside a turn (the first frame, drawn while a skin loads) has a
/// transaction of its own. Per thread.
package enum SkinFrameBatch {
    private final class State {
        var depth = 0
        var opened = false
        var commits = 0
    }

    private static let key = "DesksetSkinFrameBatch"
    /// Outermost transactions committed for frames and layer changes of skin content (measurements, tests).
    private static let commitCount = Guarded(0)
    package static var onCommit: (() -> Void)?

    private static var state: State {
        let dictionary = Thread.current.threadDictionary
        if let state = dictionary[key] as? State { return state }
        let state = State()
        dictionary[key] = state
        return state
    }

    /// Runs `body` as a turn's batch: what is presented in it is committed once, at the end (true when there was).
    @discardableResult
    package static func run(_ body: () -> Void) -> Bool {
        let state = self.state
        state.depth += 1
        body()
        state.depth -= 1
        guard state.depth == 0, state.opened else { return false }
        state.opened = false
        CATransaction.commit()
        committed()
        return true
    }

    /// A content provider is about to change its layer: inside a batch its transaction is opened now (once) and the
    /// change goes with it (true); outside one the provider commits its own (false).
    package static func join() -> Bool {
        let state = self.state
        guard state.depth > 0 else { return false }
        if !state.opened {
            state.opened = true
            CATransaction.begin()
            CATransaction.setDisableActions(true)
        }
        return true
    }

    /// An outermost transaction was committed: flushed off the main thread, and counted.
    package static func committed() {
        if !Thread.isMainThread { CATransaction.flush() }
        state.commits += 1
        commitCount.access { $0 += 1 }
        onCommit?()
    }

    /// Outermost commits so far.
    package static var commits: Int { commitCount.current }
    /// Outermost commits so far on this thread (tests).
    package static var threadCommits: Int { state.commits }
}
