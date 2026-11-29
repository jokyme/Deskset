import AppKit
import DesksetCore
import DesksetDraw

/// Draws a skin window's picture into a bitmap of its own, which the skin's frame producer presents as the contents of
/// its window's content layer (`SkinFrameProducer`, `LayerContentProvider`).
///
/// Why not AppKit's `draw(_:)`: on macOS 26 a layer-backed view's backing store is drawn through Core Animation's
/// accelerated path (CA::CG on Metal). As soon as a skin redrew every second or faster, that held 110–150 MB of
/// graphics memory per process. Measured on the release build (2026-09-27): the first-run four (Clock S, Calendar S,
/// Weather M, System M) took 187 MB with `draw(_:)` and 44 MB drawn here, for 0.55 % CPU instead of 0.32 %.
///
/// It also keeps pictures of runs of meters that did not change since the previous frame (`Meter.drawGeneration`): a
/// frame draws the meters that changed and copies the rest. Skins that redraw 30 times a second (a turning Turntable
/// label, Spectrum's bars, Studio VU's needles) would otherwise cost more than on the accelerated path (the playing
/// Turntable: 19 % of a core drawn in full, 14 % with `draw(_:)`, 6–7 % with kept pictures), and the ones that redraw
/// once a second save their static faces too (Studio VU at rest: 1.5 % → 0.7 %; System L 1.5 % → 1.1 %), for a few MB.
public final class SkinBitmapDrawing {
    /// One step of the captured drawing: the base or a top-level element, including its container composition.
    package struct Item: Equatable {
        package enum ID: Hashable { case base, element(ElementID) }
        package struct Revision: Equatable {
            package let id: ElementID
            package let generation: Int
        }
        package let id: ID
        package let drawing: [DrawItem]
        package let dependencies: [ImageDependency]
        package let revisions: [Revision]
    }

    /// A picture of consecutive items, the size of the whole skin, and the image files it was drawn from (a file
    /// replaced on disk shows in a full drawing without any meter changing: the picture is then drawn again).
    private struct Run {
        let items: [Item]
        let image: CGImage
        let files: DesksetDraw.Images.UsedFiles
    }

    /// Pictures kept per skin; runs beyond these are drawn every frame.
    package static let maxRuns = 4
    /// `DESKSET_RUNCACHE_VERIFY=1`: every frame that copies a picture is also drawn in full, and a difference is
    /// logged (once per skin). A check for development, never on by default.
    package static var verifies = ProcessInfo.processInfo.environment["DESKSET_RUNCACHE_VERIFY"] == "1"
    /// Levels per channel a copied picture may differ from direct drawing: pictures composite like direct drawing,
    /// but each 8-bit step rounds (4 measured where a turning label meets the ring over it). A stale picture differs
    /// by far more.
    package static let tolerance = 8

    public init() {}

    /// Two bitmaps, used in turn: the layer still shows the picture of one while the next frame is drawn into the
    /// other, so drawing never has to copy a picture Core Animation holds.
    private var bitmaps: [CGContext] = []
    private var nextBitmap = 0
    private var runs: [Run] = []
    /// Captured inputs at the previous frame: unchanged revisions, drawing values and resource observations can
    /// be kept. Revisions preserve the existing run partition even when an update resolves to identical pixels.
    private var previous: [Item.ID: Item] = [:]
    /// What every picture depends on besides the items (see `resetKey`).
    private var drawnFor: ResetKey?
    private var reportedDifference = false

    /// What a picture was drawn for: another skin (a refresh), size, scale, colour space, appearance or fonts.
    private struct ResetKey: Equatable {
        let context: ObjectIdentifier
        let width: Int
        let height: Int
        let scale: CGFloat
        let zoomFactor: CGFloat
        /// Compared as color spaces (`CFEqual`), not by name: a display's own profile has none.
        let space: CGColorSpace
        let environment: EnvironmentStamp
    }

    /// What the last frame did (tests): runs copied, runs drawn into a new picture, items drawn directly.
    package private(set) var lastStats = (copied: 0, made: 0, drawn: 0)

    /// Lets go of the kept pictures and both bitmaps (the picture a layer still shows keeps its own pixels): a window
    /// that cannot be seen for a while holds none of them. The next picture is drawn in full.
    public func releaseKept() {
        runs = []
        previous = [:]
        bitmaps = []
        drawnFor = nil
    }

    /// Whether it keeps anything now: bitmaps or pictures (tests).
    package var keepsPictures: Bool { !bitmaps.isEmpty || !runs.isEmpty }
    /// Pictures kept now (tests).
    package var keptRuns: Int { runs.count }
    /// Frames that differed from a full drawing (`verifies`; tests).
    package private(set) var differences = 0

    /// The skin as it is now, `size` displayed points at `scale` backing pixels per point. `size` already includes
    /// user zoom; the drawing commands are transformed by that zoom here. Nil for an empty size.
    public func picture(of skin: Skin, size: CGSize, scale: CGFloat, space: CGColorSpace, appearance: String) -> CGImage? {
        let context = SkinRenderContext.of(skin)
        let zoom = CGFloat(skin.effectiveZoomFactor)
        let environment = AppSceneEnvironment(scale: Double(scale * zoom),
                                              appearance: skin.host?.environment(for: skin).appearance ?? .light,
                                              appearanceName: appearance)
        let scene = context.sceneProjector.project(skin, environment: environment, glassSource: .published)
        return picture(scene: scene, context: context, cycle: skin.updateCount, size: size, scale: scale,
                       zoomFactor: zoom, space: space, source: skin.config)
    }

    /// Draws and keeps only captured values. The context contains graphics caches, with no live engine objects.
    package func picture(scene: WidgetScene, context: SkinRenderContext, cycle: Int, size: CGSize, scale: CGFloat,
                         zoomFactor: CGFloat = 1, space: CGColorSpace, source: String = "") -> CGImage? {
        guard size.width.isFinite, size.height.isFinite, scale.isFinite, zoomFactor.isFinite,
              size.width > 0, size.height > 0, scale > 0, zoomFactor > 0,
              (scale * zoomFactor).isFinite else { return nil }
        let pixelWidth = (size.width * scale).rounded(.up), pixelHeight = (size.height * scale).rounded(.up)
        guard pixelWidth.isFinite, pixelHeight.isFinite, pixelWidth > 0, pixelHeight > 0,
              pixelWidth <= 16384, pixelHeight <= 16384 else { return nil }
        let w = Int(pixelWidth), h = Int(pixelHeight)
        let key = ResetKey(context: ObjectIdentifier(context), width: w, height: h, scale: scale,
                           zoomFactor: zoomFactor, space: space,
                           environment: scene.environment)
        // The view's size and backing scale choose the bitmap. The user's zoom transforms the drawing commands,
        // so text and vectors are rasterized at that size instead of stretching an earlier frame.
        let drawingScale = scale * zoomFactor
        if key != drawnFor {
            drawnFor = key
            runs = []
            previous = [:]
            bitmaps = [SkinBitmapDrawing.makeContext(w, h, space), SkinBitmapDrawing.makeContext(w, h, space)]
                .compactMap { $0 }
        }
        // Pictures of image files that changed since are drawn again.
        runs.removeAll { !Images.filesUnchanged($0.files) }
        guard bitmaps.count == 2 else { return nil }
        let ctx = bitmaps[nextBitmap]
        nextBitmap = 1 - nextBitmap
        let topLevel = scene.topLevelElements
        let drawingRuns = scene.drawingRuns
        var items = [Item(id: .base, drawing: scene.background, dependencies: scene.backgroundImageDependencies, revisions: [])]
        for (index, element) in topLevel.enumerated() {
            let children = element.isContainer ? scene.elements.filter { $0.container == element.id } : []
            items.append(Item(id: .element(element.id), drawing: drawingRuns[index + 1],
                              dependencies: element.imageDependencies + children.filter { $0.visibility == .visible }.flatMap(\.imageDependencies),
                              revisions: ([element] + children).map { Item.Revision(id: $0.id, generation: $0.drawGeneration) }))
        }
        let stable = items.map { previous[$0.id] == $0 }
        previous = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })

        var kept: [Run] = []
        var stats = (copied: 0, made: 0, drawn: 0)
        // The bitmap still holds an older frame: the first picture replaces all of it, else it is cleared first.
        var started = false
        func drawDirectly(_ range: Range<Int>) {
            if !started { ctx.clear(CGRect(x: 0, y: 0, width: w, height: h)) }
            started = true
            SkinBitmapDrawing.draw(items: range, drawingRuns, context: context, cycle: cycle, into: ctx, height: h,
                                   scale: drawingScale)
            stats.drawn += range.count
        }
        func place(_ image: CGImage) {
            copy(image, into: ctx, w, h, replacing: !started)
            started = true
        }
        var index = 0
        while index < items.count {
            guard stable[index] else {
                drawDirectly(index..<index + 1)
                index += 1
                continue
            }
            var end = index + 1
            while end < items.count && stable[end] { end += 1 }
            let runItems = Array(items[index..<end])
            if let run = runs.first(where: { $0.items == runItems }) {
                place(run.image)
                kept.append(run)
                stats.copied += 1
            } else if kept.count < SkinBitmapDrawing.maxRuns,
                      let picture = SkinBitmapDrawing.makeContext(w, h, space) {
                let range = index..<end
                let files = Images.recordingFiles {
                    SkinBitmapDrawing.draw(items: range, drawingRuns, context: context, cycle: cycle, into: picture,
                                           height: h, scale: drawingScale)
                }
                if let image = picture.makeImage() {
                    place(image)
                    kept.append(Run(items: runItems, image: image, files: files))
                    stats.made += 1
                } else {
                    drawDirectly(index..<end)
                }
            } else {
                drawDirectly(index..<end)
            }
            index = end
        }
        if !started { ctx.clear(CGRect(x: 0, y: 0, width: w, height: h)) }
        runs = kept
        lastStats = stats
        let image = ctx.makeImage()
        if SkinBitmapDrawing.verifies, stats.copied > 0, let image {
            verify(image, scene, context, cycle, w, h, drawingScale, space, source: source)
        }
        return image
    }

    package static func makeContext(_ w: Int, _ h: Int, _ space: CGColorSpace) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    }

    /// Draws captured runs (0 is the base) in skin coordinates: top-left origin, points.
    package static func draw(items range: Range<Int>, _ runs: [[DrawItem]], context: SkinRenderContext, cycle: Int,
                             into ctx: CGContext, height: Int, scale: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: scale, y: -scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        let target = DrawTarget.prepareOwnedBitmap(ctx, glass: .hitArea)
        for i in range {
            // Real glass is behind the content layer; these values only catch its mouse input.
            DesksetDraw.DrawExecutor.draw(runs[i], in: ctx, context: context.drawing, cycle: cycle, target: target)
        }
        NSGraphicsContext.restoreGraphicsState()
        ctx.restoreGState()
    }

    /// A picture of the whole skin's size, pixel for pixel: over what is there, or `replacing` it.
    private func copy(_ image: CGImage, into ctx: CGContext, _ w: Int, _ h: Int, replacing: Bool = false) {
        SkinBitmapDrawing.copy(image, into: ctx, w, h, replacing: replacing)
    }

    package static func copy(_ image: CGImage, into ctx: CGContext, _ w: Int, _ h: Int, replacing: Bool = false) {
        ctx.saveGState()
        ctx.interpolationQuality = .none
        if replacing { ctx.setBlendMode(.copy) }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.restoreGState()
    }

    /// Compares `image` with the skin drawn in full (see `tolerance`).
    private func verify(_ image: CGImage, _ scene: WidgetScene, _ context: SkinRenderContext, _ cycle: Int,
                        _ w: Int, _ h: Int, _ scale: CGFloat, _ space: CGColorSpace, source: String) {
        guard let full = SkinBitmapDrawing.fullDrawing(scene: scene, context: context, cycle: cycle,
                                                       w, h, scale: scale, space: space),
              let found = SkinBitmapDrawing.difference(image, full) else { return }
        guard found.worst > SkinBitmapDrawing.tolerance else { return }
        differences += 1
        if !reportedDifference {
            reportedDifference = true
            RenderLog.write("Kept pictures differ from a full drawing by \(found.worst) at pixel \(found.x),\(found.y)",
                            level: .warning, source: source)
        }
    }

    /// The skin drawn in full into a new bitmap of `w`×`h` pixels, as a picture draws it (glass as the window's hit
    /// areas); nil when the bitmap cannot be made. Engine access ends at projection.
    package static func fullDrawing(of skin: Skin, _ w: Int, _ h: Int, scale: CGFloat, space: CGColorSpace) -> CGContext? {
        let context = SkinRenderContext.of(skin)
        let drawingScale = scale * CGFloat(skin.effectiveZoomFactor)
        let scene = context.sceneProjector.project(skin, environment: AppSceneEnvironment(
            scale: Double(drawingScale), appearance: skin.host?.environment(for: skin).appearance ?? .light,
            appearanceName: NSAppearance.currentDrawing().name.rawValue), glassSource: .published)
        return fullDrawing(scene: scene, context: context, cycle: skin.updateCount, w, h, scale: drawingScale, space: space)
    }

    package static func fullDrawing(scene: WidgetScene, context: SkinRenderContext, cycle: Int, _ w: Int, _ h: Int,
                                    scale: CGFloat, space: CGColorSpace) -> CGContext? {
        guard let ctx = makeContext(w, h, space) else { return nil }
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        let runs = scene.drawingRuns
        draw(items: 0..<runs.count, runs, context: context, cycle: cycle, into: ctx, height: h, scale: scale)
        return ctx
    }

    /// How `image` differs from `ctx`'s pixels: the largest difference of one channel, where it is, and how many
    /// pixels differ by more than `tolerance`. Nil when they cannot be compared (another size, no pixels).
    package struct Difference: Equatable {
        package var worst = 0
        package var x = 0
        package var y = 0
        package var pixels = 0
    }

    package static func difference(_ image: CGImage, _ ctx: CGContext) -> Difference? {
        guard image.width == ctx.width, image.height == ctx.height, let space = ctx.colorSpace,
              let copy = makeContext(image.width, image.height, space),
              let b = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        copy.setBlendMode(.copy)
        copy.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let a = copy.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let rowA = copy.bytesPerRow, rowB = ctx.bytesPerRow, rowBytes = image.width * 4
        var found = Difference()
        for y in 0..<image.height {
            let pa = a + y * rowA, pb = b + y * rowB
            if memcmp(pa, pb, rowBytes) == 0 { continue }
            var x = 0
            while x < rowBytes {
                var pixel = 0
                for c in 0..<4 { pixel = max(pixel, abs(Int(pa[x + c]) - Int(pb[x + c]))) }
                if pixel > tolerance { found.pixels += 1 }
                if pixel > found.worst {
                    found.worst = pixel
                    found.x = x / 4
                    found.y = y
                }
                x += 4
            }
        }
        return found
    }
}
