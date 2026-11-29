#!/bin/bash
set -euo pipefail

# Verifies that an independent SwiftPM package can depend only on DesksetCore and DesksetRender
# (without the Deskset executable or AppController), load a Rainmeter skin with a fixed clock and
# local image, update, mount an NSView, render bitmaps, and tear down cleanly.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PACKAGE_ID="$(basename "$ROOT")"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/Package.swift" <<EOF
// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RenderConsumerSmoke",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(path: "$ROOT"),
    ],
    targets: [
        .executableTarget(
            name: "RenderConsumerSmoke",
            dependencies: [
                .product(name: "DesksetCore", package: "$PACKAGE_ID"),
                .product(name: "DesksetRender", package: "$PACKAGE_ID"),
            ]
        ),
    ]
)
EOF

mkdir -p "$WORK/Sources/RenderConsumerSmoke"
cat > "$WORK/Sources/RenderConsumerSmoke/main.swift" <<'EOF'
import AppKit
import CoreGraphics
import DesksetCore
import DesksetRender
import Foundation

@MainActor
func run() throws {
    let args = CommandLine.arguments
    guard args.count >= 4 else {
        fputs("Usage: RenderConsumerSmoke <repoRoot> <clockOutPNG> <imageOutPNG>\n", stderr)
        exit(2)
    }
    let repoRoot = URL(fileURLWithPath: args[1])
    let clockOut = URL(fileURLWithPath: args[2])
    let imageOut = URL(fileURLWithPath: args[3])

    let fixedDate = ISO8601DateFormatter().date(from: "2026-11-29T09:41:00Z")!
    let utc = TimeZone(identifier: "UTC")!
    let fixedClock = SkinClock(now: { fixedDate }, uptime: { 1234 }, timeZone: { utc })
    let fixedEnv = SkinEnvironment(
        windowFrame: SkinRect(width: 170, height: 170),
        screens: [SkinScreen(area: SkinRect(width: 1920, height: 1080), workArea: SkinRect(width: 1920, height: 1080))],
        settingsPath: NSTemporaryDirectory(),
        appearance: .light,
        locale: Locale(identifier: "en_US"),
        preferredLanguages: ["en"]
    )

    // 1. Load, update, mount, draw, and close a fixed-clock skin.
    let clockConfig = RainmeterSkinConfiguration(
        skinsDirectory: repoRoot.appendingPathComponent("DefaultSkins", isDirectory: true),
        environment: fixedEnv,
        appearanceName: NSAppearance.Name.aqua.rawValue,
        scale: 2.0,
        clock: fixedClock,
        random: SkinRandom(seed: 42)
    )
    let clockSession = try RainmeterSkinSession(
        fileURL: repoRoot.appendingPathComponent("DefaultSkins/Stationery/Clock/Small.ini"),
        configuration: clockConfig
    )
    precondition(clockSession.updateCount == 1, "Expected updateCount == 1 after init")
    clockSession.update()
    precondition(clockSession.updateCount == 2, "Expected updateCount == 2 after update()")
    let clockView = clockSession.mountView()
    precondition(clockView.presentedFrameCount == 1, "Expected 1 presented frame on mounted view")
    precondition(clockSession.currentSize.width > 0 && clockSession.currentSize.height > 0, "Expected non-zero clock size")
    guard let clockImage = clockSession.renderBitmap() else {
        fputs("Failed to render clock bitmap\n", stderr)
        exit(1)
    }
    try writePNG(clockImage, to: clockOut)

    let stringValues = clockSession.skin.meters.compactMap { ($0 as? StringMeter)?.text }.filter { !$0.isEmpty }
    precondition(stringValues.contains(where: { $0.contains("09") || $0.contains("41") }), "Expected formatted time in clock meters: \(stringValues)")

    clockSession.unmountView()
    clockSession.close()
    precondition(clockSession.isClosed, "Expected clock session to be closed")
    precondition(clockSession.renderBitmap() == nil, "Expected nil bitmap after close")

    // 2. Load, update, render, and close a local-image skin.
    let imageConfig = RainmeterSkinConfiguration(
        skinsDirectory: repoRoot.appendingPathComponent("TestSkins/Image", isDirectory: true),
        environment: fixedEnv,
        appearanceName: NSAppearance.Name.aqua.rawValue,
        scale: 2.0,
        clock: fixedClock,
        random: SkinRandom(seed: 42)
    )
    let imageSession = try RainmeterSkinSession(
        fileURL: repoRoot.appendingPathComponent("TestSkins/Image/ImageMeters/ImageGeometry.ini"),
        configuration: imageConfig
    )
    guard let img = imageSession.renderBitmap() else {
        fputs("Failed to render local-image bitmap\n", stderr)
        exit(1)
    }
    precondition(img.width == 1062 && img.height == 1372, "Expected 531x686 @2x -> 1062x1372, got \(img.width)x\(img.height)")
    try writePNG(img, to: imageOut)
    imageSession.close()
    precondition(imageSession.isClosed, "Expected image session to be closed")

    print("RenderConsumerSmoke OK: clock=\(clockImage.width)x\(clockImage.height) texts=\(stringValues.joined(separator: " | ")) image=\(img.width)x\(img.height)")
}

func writePNG(_ image: CGImage, to url: URL) throws {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    try data.write(to: url)
}

try MainActor.assumeIsolated {
    try run()
}
EOF

swift run --package-path "$WORK" RenderConsumerSmoke "$ROOT" "$WORK/clock.png" "$WORK/image.png"
test -s "$WORK/clock.png"
test -s "$WORK/image.png"
echo "Independent SwiftPM consumer test passed."
