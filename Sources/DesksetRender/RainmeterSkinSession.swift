import AppKit
import CoreGraphics
import DesksetCore
import DesksetDraw
import Foundation

/// Host-supplied configuration for loading and rendering one Rainmeter skin through `RainmeterSkinSession`.
public struct RainmeterSkinConfiguration {
    public var skinsDirectory: URL
    public var settingsDirectory: URL?
    public var environment: SkinEnvironment
    public var appearanceName: String
    public var scale: CGFloat
    public var clock: SkinClock?
    public var random: SkinRandom?
    public var systemData: (any SystemDataSource)?
    public var sideEffects: (any SideEffects)?
    public var sourceProvider: (any SourceProvider)?
    public var executor: (any SkinExecutor)?
    public var actionPolicy: (any SkinActionPolicy)?

    public init(
        skinsDirectory: URL,
        settingsDirectory: URL? = nil,
        environment: SkinEnvironment = SkinEnvironment(),
        appearanceName: String = NSAppearance.Name.aqua.rawValue,
        scale: CGFloat = 2.0,
        clock: SkinClock? = nil,
        random: SkinRandom? = nil,
        systemData: (any SystemDataSource)? = nil,
        sideEffects: (any SideEffects)? = nil,
        sourceProvider: (any SourceProvider)? = nil,
        executor: (any SkinExecutor)? = nil,
        actionPolicy: (any SkinActionPolicy)? = nil
    ) {
        self.skinsDirectory = skinsDirectory
        self.settingsDirectory = settingsDirectory
        self.environment = environment
        self.appearanceName = appearanceName
        self.scale = scale
        self.clock = clock
        self.random = random
        self.systemData = systemData
        self.sideEffects = sideEffects
        self.sourceProvider = sourceProvider
        self.executor = executor
        self.actionPolicy = actionPolicy
    }
}

/// Optional callbacks delivered by `RainmeterSkinSession` to its host without coupling to any app controller.
public protocol RainmeterSkinHostDelegate: AnyObject {
    func rainmeterSkinNeedsDisplay(_ session: RainmeterSkinSession)
    func rainmeterSkin(_ session: RainmeterSkinSession, handle bang: Bang) -> Bool
    func rainmeterSkin(_ session: RainmeterSkinSession, forward bang: Bang, toConfig config: String)
    func rainmeterSkin(_ session: RainmeterSkinSession, execute target: String, arguments: [String])
    func rainmeterSkin(_ session: RainmeterSkinSession, log message: String, level: SkinLogLevel)
}

public extension RainmeterSkinHostDelegate {
    func rainmeterSkinNeedsDisplay(_ session: RainmeterSkinSession) {}
    func rainmeterSkin(_ session: RainmeterSkinSession, handle bang: Bang) -> Bool { false }
    func rainmeterSkin(_ session: RainmeterSkinSession, forward bang: Bang, toConfig config: String) {}
    func rainmeterSkin(_ session: RainmeterSkinSession, execute target: String, arguments: [String]) {}
    func rainmeterSkin(_ session: RainmeterSkinSession, log message: String, level: SkinLogLevel) {}
}

/// Default no-op system readings used when a standalone consumer does not supply a live `SystemDataSource`.
public final class NullSystemDataSource: SystemDataSource {
    public init() {}
    public var processorCount: Int { 1 }
    public func cpuUsage(processor: Int) -> Double { 0 }
    public func memoryStatus() -> MemoryStatus { MemoryStatus() }
    public func networkInterfaces() -> [String] { [] }
    public func networkCounters(interface: String?) -> NetworkCounters { NetworkCounters(received: 0, sent: 0) }
    public func diskSpace(path: String) -> (total: Double, free: Double)? { nil }
    public func uptime() -> TimeInterval { 0 }
    public func battery() -> BatteryStatus? { nil }
    public func isProcessRunning(_ name: String) -> Bool { false }
    public func sysInfo(type: String, data: String) -> (number: Double, string: String?)? { nil }
}

/// Flipped NSView hosting a `LayerContentProvider` for standalone Rainmeter skin presentation
/// and forwarding pointer/mouse interactions to its attached `RainmeterSkinSession`.
@MainActor
public final class RainmeterSkinCanvasView: NSView {
    public override var isFlipped: Bool { true }
    fileprivate var contentProvider: LayerContentProvider?
    public weak var session: RainmeterSkinSession?
    /// Invoked on right-click when the skin does not consume the event with a Rainmeter right-mouse action.
    public var onContextMenu: ((NSEvent) -> Void)?

    private var trackingArea: NSTrackingArea?
    private var leftPressOwnedBySkin = false
    private var rightPressHandledBySkin = false

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        contentProvider = LayerContentProvider(in: self)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public var presentedFrameCount: Int {
        contentProvider?.presentedCount ?? 0
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    /// Maps an `NSEvent` window location into the mounted session's current zoomed skin point space,
    /// accounting cleanly for any host aspect scaling of the canvas view.
    public func skinPoint(for event: NSEvent) -> CGPoint {
        let local = convert(event.locationInWindow, from: nil)
        guard let session, bounds.width > 0, bounds.height > 0 else { return local }
        let size = session.currentSize
        guard size.width > 0, size.height > 0 else { return local }
        return CGPoint(
            x: local.x * (size.width / bounds.width),
            y: local.y * (size.height / bounds.height)
        )
    }

    public override func mouseDown(with event: NSEvent) {
        guard let session, !session.isClosed else {
            super.mouseDown(with: event)
            return
        }
        if event.modifierFlags.contains(.control) {
            leftPressOwnedBySkin = false
            if let onContextMenu {
                onContextMenu(event)
            } else {
                super.mouseDown(with: event)
            }
            return
        }
        let point = skinPoint(for: event)
        let wantsClick = session.wantsLeftClick(at: point)
        let handled = session.handleMouseDown(at: point, button: .left, clickCount: event.clickCount)
        leftPressOwnedBySkin = wantsClick || handled
        if !leftPressOwnedBySkin {
            super.mouseDown(with: event)
        }
    }

    public override func mouseDragged(with event: NSEvent) {
        guard let session, !session.isClosed else {
            super.mouseDragged(with: event)
            return
        }
        let point = skinPoint(for: event)
        session.handleMouseDragged(to: point)
        if !leftPressOwnedBySkin {
            super.mouseDragged(with: event)
        }
    }

    public override func mouseUp(with event: NSEvent) {
        let owned = leftPressOwnedBySkin
        leftPressOwnedBySkin = false
        guard let session, !session.isClosed else {
            super.mouseUp(with: event)
            return
        }
        let point = skinPoint(for: event)
        _ = session.handleMouseUp(at: point, button: .left)
        if !owned {
            super.mouseUp(with: event)
        }
    }

    public override func rightMouseDown(with event: NSEvent) {
        rightPressHandledBySkin = false
        guard let session, !session.isClosed else {
            super.rightMouseDown(with: event)
            return
        }
        if event.modifierFlags.contains(.control) {
            if let onContextMenu {
                onContextMenu(event)
            } else {
                super.rightMouseDown(with: event)
            }
            return
        }
        let point = skinPoint(for: event)
        let hasRightAction = session.hasMouseAction(.rightDown, at: point)
            || session.hasMouseAction(.rightUp, at: point)
            || session.hasMouseAction(.rightDoubleClick, at: point)
        if hasRightAction {
            rightPressHandledBySkin = session.handleMouseDown(at: point, button: .right, clickCount: event.clickCount) || true
        } else if let onContextMenu {
            onContextMenu(event)
        } else {
            super.rightMouseDown(with: event)
        }
    }

    public override func rightMouseUp(with event: NSEvent) {
        let handledDown = rightPressHandledBySkin
        rightPressHandledBySkin = false
        guard let session, !session.isClosed else {
            super.rightMouseUp(with: event)
            return
        }
        if handledDown {
            let point = skinPoint(for: event)
            _ = session.handleMouseUp(at: point, button: .right)
        } else {
            super.rightMouseUp(with: event)
        }
    }

    public override func otherMouseDown(with event: NSEvent) {
        guard let session, !session.isClosed, let button = Self.otherButton(for: event) else {
            super.otherMouseDown(with: event)
            return
        }
        let point = skinPoint(for: event)
        if !session.handleMouseDown(at: point, button: button, clickCount: event.clickCount) {
            super.otherMouseDown(with: event)
        }
    }

    public override func otherMouseUp(with event: NSEvent) {
        guard let session, !session.isClosed, let button = Self.otherButton(for: event) else {
            super.otherMouseUp(with: event)
            return
        }
        let point = skinPoint(for: event)
        if !session.handleMouseUp(at: point, button: button) {
            super.otherMouseUp(with: event)
        }
    }

    public override func mouseMoved(with event: NSEvent) {
        guard let session, !session.isClosed else { return }
        session.handleMouseMoved(to: skinPoint(for: event))
    }

    public override func mouseExited(with event: NSEvent) {
        guard let session, !session.isClosed else { return }
        session.handleMouseExited()
    }

    public override func scrollWheel(with event: NSEvent) {
        guard let session, !session.isClosed else {
            super.scrollWheel(with: event)
            return
        }
        if !session.handleScroll(at: skinPoint(for: event), deltaY: event.scrollingDeltaY, deltaX: event.scrollingDeltaX) {
            super.scrollWheel(with: event)
        }
    }

    private static func otherButton(for event: NSEvent) -> MouseButton? {
        switch event.buttonNumber {
        case 2: return .middle
        case 3: return .x1
        case 4: return .x2
        default: return nil
        }
    }
}

/// Minimal closed-loop Rainmeter skin lifecycle: load -> update -> draw/present -> teardown.
/// Shared by Deskset and any independent SwiftPM host without depending on AppController.
public final class RainmeterSkinSession: SkinHost, SkinImageQueries {
    public let skin: Skin
    public let fileURL: URL
    public let config: String
    public let file: String
    public private(set) var isClosed = false
    public var environment: SkinEnvironment
    public var appearanceName: String
    public var scale: CGFloat
    public weak var delegate: (any RainmeterSkinHostDelegate)?

    private let bitmapDrawing = SkinBitmapDrawing()
    private var mountedView: RainmeterSkinCanvasView?
    private var mountedProvider: LayerContentProvider?
    private static let configureSymbolsOnce: Void = {
        DesksetDraw.Images.configure(symbols: AppSymbolRasterizer())
    }()

    public static func ensureDrawingConfigured() {
        _ = configureSymbolsOnce
    }

    public init(
        fileURL: URL,
        config: String? = nil,
        configuration: RainmeterSkinConfiguration,
        delegate: (any RainmeterSkinHostDelegate)? = nil
    ) throws {
        Self.ensureDrawingConfigured()
        let standardizedFile = fileURL.standardizedFileURL
        let standardizedSkins = configuration.skinsDirectory.standardizedFileURL
        let resolvedConfig = config ?? Self.deriveConfigName(fileURL: standardizedFile, skinsDirectory: standardizedSkins)
        self.fileURL = standardizedFile
        self.config = resolvedConfig
        self.file = standardizedFile.lastPathComponent
        self.environment = configuration.environment
        self.appearanceName = configuration.appearanceName
        self.scale = configuration.scale
        self.delegate = delegate

        if let settingsDir = configuration.settingsDirectory {
            var path = settingsDir.standardizedFileURL.path
            if !path.hasSuffix("/") { path += "/" }
            self.environment.settingsPath = path
        }

        let loaded = Skin(
            config: resolvedConfig,
            fileURL: standardizedFile,
            skinsDirectory: standardizedSkins,
            system: configuration.systemData ?? NullSystemDataSource(),
            host: nil
        )
        if let clock = configuration.clock { loaded.skinClock = clock }
        if let random = configuration.random { loaded.random = random }
        if let executor = configuration.executor { loaded.executor = executor }
        if let sideEffects = configuration.sideEffects { loaded.sideEffects = sideEffects }
        if let sourceProvider = configuration.sourceProvider { loaded.sourceProvider = sourceProvider }
        if let actionPolicy = configuration.actionPolicy { loaded.actionPolicy = actionPolicy }

        self.skin = loaded
        loaded.host = self
        try loaded.load()
        _ = Fonts.registerFonts(for: loaded)
        loaded.update()
    }

    deinit {
        if !isClosed {
            close()
        }
    }

    public var currentSize: CGSize {
        let zoom = CGFloat(skin.effectiveZoomFactor)
        return CGSize(
            width: max(0, CGFloat(skin.width) * zoom),
            height: max(0, CGFloat(skin.height) * zoom)
        )
    }

    public var updateCount: Int { skin.updateCount }

    /// Runs one Rainmeter update cycle (measures, formulas, meters, hit map).
    public func update() {
        guard !isClosed else { return }
        skin.update()
    }

    /// Draws the current skin state directly into a flipped CoreGraphics context.
    public func draw(in context: CGContext, glass: SkinRenderer.GlassDrawing = .placeholder(dark: nil)) {
        guard !isClosed else { return }
        SkinRenderer.drawZoomed(skin, in: context, glass: glass)
    }

    /// Draws the current skin state into a CGImage using the shared `SkinBitmapDrawing` pipeline.
    public func renderBitmap(
        scale overrideScale: CGFloat? = nil,
        colorSpace: CGColorSpace? = nil,
        appearanceName overrideAppearance: String? = nil
    ) -> CGImage? {
        guard !isClosed else { return nil }
        let drawScale = overrideScale ?? scale
        let drawSpace = colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let drawAppearance = overrideAppearance ?? appearanceName
        let size = currentSize
        guard size.width > 0, size.height > 0 else { return nil }
        return bitmapDrawing.picture(of: skin, size: size, scale: drawScale, space: drawSpace, appearance: drawAppearance)
    }

    /// Creates or returns a lightweight layer-backed NSView using `LayerContentProvider`.
    @MainActor
    public func mountView() -> RainmeterSkinCanvasView {
        if let existing = mountedView {
            existing.session = self
            return existing
        }
        let size = currentSize
        let view = RainmeterSkinCanvasView(frame: NSRect(origin: .zero, size: size))
        view.session = self
        view.contentProvider?.setScale(scale)
        view.contentProvider?.setVisible(true)
        mountedView = view
        mountedProvider = view.contentProvider
        presentFrame()
        return view
    }

    // MARK: - Shared Rainmeter Mouse Input

    private func logicalSkinPoint(from point: CGPoint) -> (x: Double, y: Double) {
        let zoom = max(0.01, skin.effectiveZoomFactor)
        return (Double(point.x) / zoom, Double(point.y) / zoom)
    }

    /// True when a meter or `[Rainmeter]` handles the given mouse action at `point` (in current zoomed skin points).
    public func hasMouseAction(_ kind: MouseEventKind, at point: CGPoint) -> Bool {
        guard !isClosed else { return false }
        let (x, y) = logicalSkinPoint(from: point)
        return skin.hasAction(kind, x: x, y: y)
    }

    /// True when a left click at `point` targets a button or a Rainmeter left-click action rather than a plain drag area.
    public func wantsLeftClick(at point: CGPoint) -> Bool {
        guard !isClosed else { return false }
        let (x, y) = logicalSkinPoint(from: point)
        return skin.isOnButton(x: x, y: y)
            || skin.hasAction(.leftDown, x: x, y: y)
            || skin.hasAction(.leftUp, x: x, y: y)
            || skin.hasAction(.leftDoubleClick, x: x, y: y)
    }

    /// Dispatches a mouse press (and double-click when applicable) through `DesksetCore.Skin` and presents any redraw.
    @MainActor
    @discardableResult
    public func handleMouseDown(at point: CGPoint, button: MouseButton = .left, clickCount: Int = 1) -> Bool {
        guard !isClosed else { return false }
        let (x, y) = logicalSkinPoint(from: point)
        let isDouble = clickCount >= 2 && clickCount % 2 == 0
        skin.pointerEvent(.pressed(button, doubleClick: isDouble), x: x, y: y)
        guard !isClosed else { return true }
        let (downKind, doubleKind) = Self.downKinds(for: button)
        var handled = false
        if isDouble, let doubleKind, skin.hasAction(doubleKind, x: x, y: y) {
            if skin.mouseEvent(doubleKind, x: x, y: y) { handled = true }
            guard !isClosed else { return true }
        }
        if skin.mouseEvent(downKind, x: x, y: y) { handled = true }
        if !isClosed {
            _ = presentFrame()
            if handled { delegate?.rainmeterSkinNeedsDisplay(self) }
        }
        return handled
    }

    /// Dispatches a mouse drag position to pointer observers (`Plugin=Mouse`).
    @MainActor
    public func handleMouseDragged(to point: CGPoint) {
        guard !isClosed else { return }
        let (x, y) = logicalSkinPoint(from: point)
        skin.pointerEvent(.dragged, x: x, y: y)
    }

    /// Dispatches a mouse button release through `DesksetCore.Skin` and presents any redraw.
    @MainActor
    @discardableResult
    public func handleMouseUp(at point: CGPoint, button: MouseButton = .left) -> Bool {
        guard !isClosed else { return false }
        let (x, y) = logicalSkinPoint(from: point)
        skin.pointerEvent(.released(button), x: x, y: y)
        guard !isClosed else { return true }
        let handled = skin.mouseEvent(Self.upKind(for: button), x: x, y: y)
        if !isClosed {
            _ = presentFrame()
            if handled { delegate?.rainmeterSkinNeedsDisplay(self) }
        }
        return handled
    }

    /// Dispatches pointer movement for `MouseOverAction` / `MouseLeaveAction` and button hover state.
    @MainActor
    public func handleMouseMoved(to point: CGPoint) {
        guard !isClosed else { return }
        let (x, y) = logicalSkinPoint(from: point)
        skin.pointerEvent(.moved, x: x, y: y)
        guard !isClosed else { return }
        skin.mouseMoved(x: x, y: y)
        if !isClosed {
            _ = presentFrame()
        }
    }

    /// Clears hover state and runs `MouseLeaveAction` when the pointer leaves the skin view.
    @MainActor
    public func handleMouseExited() {
        guard !isClosed else { return }
        skin.pointerEvent(.exited, x: -1, y: -1)
        guard !isClosed else { return }
        skin.mouseExited()
        if !isClosed {
            _ = presentFrame()
        }
    }

    /// Dispatches scroll wheel notches to Rainmeter mouse scroll actions.
    @MainActor
    @discardableResult
    public func handleScroll(at point: CGPoint, deltaY: CGFloat, deltaX: CGFloat = 0) -> Bool {
        guard !isClosed else { return false }
        let kind: MouseEventKind
        if abs(deltaY) >= abs(deltaX), deltaY != 0 {
            kind = deltaY > 0 ? .scrollUp : .scrollDown
        } else if deltaX != 0 {
            kind = deltaX > 0 ? .scrollLeft : .scrollRight
        } else {
            return false
        }
        let (x, y) = logicalSkinPoint(from: point)
        skin.pointerEvent(.scrolled(kind), x: x, y: y)
        guard !isClosed else { return true }
        let handled = skin.mouseEvent(kind, x: x, y: y)
        if !isClosed {
            _ = presentFrame()
            if handled { delegate?.rainmeterSkinNeedsDisplay(self) }
        }
        return handled
    }

    /// Cancels an active press (for example when a press transitions into a host window drag).
    @MainActor
    public func cancelMousePress() {
        guard !isClosed else { return }
        skin.cancelMousePress()
    }

    private static func downKinds(for button: MouseButton) -> (MouseEventKind, MouseEventKind?) {
        switch button {
        case .left: return (.leftDown, .leftDoubleClick)
        case .right: return (.rightDown, .rightDoubleClick)
        case .middle: return (.middleDown, .middleDoubleClick)
        case .x1: return (.x1Down, .x1DoubleClick)
        case .x2: return (.x2Down, .x2DoubleClick)
        }
    }

    private static func upKind(for button: MouseButton) -> MouseEventKind {
        switch button {
        case .left: return .leftUp
        case .right: return .rightUp
        case .middle: return .middleUp
        case .x1: return .x1Up
        case .x2: return .x2Up
        }
    }

    /// Renders and presents the current frame to the mounted `RainmeterSkinCanvasView`, if any.
    @MainActor
    @discardableResult
    public func presentFrame() -> Bool {
        guard !isClosed, let view = mountedView, let provider = view.contentProvider else { return false }
        let size = currentSize
        if view.frame.size != size {
            view.setFrameSize(size)
        }
        guard let image = renderBitmap() else { return false }
        provider.setScale(scale)
        provider.present(SkinFrame(image: image, scale: scale))
        return true
    }

    /// Unmounts the view on the main actor (safe to call before `close()`).
    @MainActor
    public func unmountView() {
        let provider = mountedProvider ?? mountedView?.contentProvider
        mountedProvider = nil
        mountedView = nil
        provider?.teardown()
    }

    /// Releases drawing caches, tears down mounted view content, runs `OnCloseAction`, and detaches host.
    public func close() {
        guard !isClosed else { return }
        isClosed = true
        bitmapDrawing.releaseKept()
        let provider = mountedProvider
        mountedProvider = nil
        mountedView = nil
        provider?.teardown()
        skin.close()
        skin.renderContext = nil
        skin.host = nil
    }

    // MARK: - SkinHost

    public func skinNeedsDisplay(_ skin: Skin) {
        delegate?.rainmeterSkinNeedsDisplay(self)
    }

    public func skin(_ skin: Skin, handle bang: Bang) -> Bool {
        delegate?.rainmeterSkin(self, handle: bang) ?? false
    }

    public func skin(_ skin: Skin, forward bang: Bang, toConfig config: String) {
        delegate?.rainmeterSkin(self, forward: bang, toConfig: config)
    }

    public func skin(_ skin: Skin, execute target: String, arguments: [String]) {
        delegate?.rainmeterSkin(self, execute: target, arguments: arguments)
    }

    public func skin(_ skin: Skin, log message: String, level: SkinLogLevel) {
        delegate?.rainmeterSkin(self, log: message, level: level)
    }

    public func textSize(_ text: String, style: TextStyle, wrapWidth: Double?, for skin: Skin) -> (width: Double, height: Double) {
        SkinRenderer.textSize(text, style: style, wrapWidth: wrapWidth, for: skin)
    }

    public func textEditLayout(_ text: String, style: TextStyle, viewport: SkinRect, multiline: Bool, for skin: Skin) -> TextEditLayout {
        SkinRenderer.textEditLayout(text, style: style, viewport: viewport, multiline: multiline, for: skin)
    }

    public func imageSize(atPath path: String) -> (width: Double, height: Double)? {
        DesksetDraw.Images.size(atPath: path).map { (Double($0.width), Double($0.height)) }
    }

    public func environment(for skin: Skin) -> SkinEnvironment {
        environment
    }

    // MARK: - SkinImageQueries

    public func imageExifOrientation(atPath path: String) -> Int {
        DesksetDraw.Images.exifOrientation(atPath: path)
    }

    public func imagePixelAlpha(atPath path: String, x: Int, y: Int, exifOriented: Bool) -> Double? {
        DesksetDraw.Images.pixelAlpha(atPath: path, x: x, y: y, oriented: exifOriented)
    }

    // MARK: - Helpers

    private static func deriveConfigName(fileURL: URL, skinsDirectory: URL) -> String {
        let folder = fileURL.deletingLastPathComponent().path
        let root = skinsDirectory.path
        if folder.hasPrefix(root + "/") {
            let rel = String(folder.dropFirst(root.count + 1))
            return rel.replacingOccurrences(of: "/", with: "\\")
        }
        return fileURL.deletingLastPathComponent().lastPathComponent
    }
}
