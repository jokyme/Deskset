import CoreGraphics
import DesksetCore
import DesksetDraw

package typealias PreparedImage = DesksetDraw.PreparedImage

extension SkinRenderer {
    package static func drawImage(_ meter: ImageMeter, _ ctx: CGContext) {
        drawImage(meter.lower(), ctx)
    }

    package static func drawImage(_ draw: ImageDraw, _ ctx: CGContext) {
        DesksetDraw.ImageRenderer.draw(draw, in: ctx)
    }

    package static func drawnDecodePath(_ path: String, options: ImageOptions, drawn: CGSize, fit: Bool,
                                in ctx: CGContext) -> String {
        DesksetDraw.ImageRenderer.drawnDecodePath(path, options: options, drawn: drawn, fit: fit, in: ctx)
    }

    package static func drawnDecodePath(_ path: String, options: ImageOptions, drawn: CGSize, fit: Bool,
                                target: DrawTarget) -> String {
        DesksetDraw.ImageRenderer.drawnDecodePath(path, options: options, drawn: drawn, fit: fit, target: target)
    }

    package static func drawImageFile(atPath path: String, options: ImageOptions, in rect: CGRect,
                              preserveAspectRatio: Int = 0, tile: Bool = false, scaleMargins: SkinInsets? = nil,
                              _ ctx: CGContext) {
        DesksetDraw.ImageRenderer.drawImageFile(atPath: path, options: options, in: rect,
                                                preserveAspectRatio: preserveAspectRatio, tile: tile,
                                                scaleMargins: scaleMargins, ctx)
    }

    package static func drawMasked(_ prepared: PreparedImage, maskPath: String, maskOptions: ImageOptions, in area: CGRect,
                           _ ctx: CGContext) {
        DesksetDraw.ImageRenderer.drawMasked(prepared, maskPath: maskPath, maskOptions: maskOptions, in: area, ctx)
    }

    package static func drawMasked(_ prepared: PreparedImage, maskPath: String, maskOptions: ImageOptions, in area: CGRect,
                           _ ctx: CGContext, target: DrawTarget) {
        DesksetDraw.ImageRenderer.drawMasked(prepared, maskPath: maskPath, maskOptions: maskOptions, in: area, ctx,
                                            target: target)
    }
}
