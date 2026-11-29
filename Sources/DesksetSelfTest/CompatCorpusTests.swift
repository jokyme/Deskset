import Foundation
@testable import DesksetCore

/// Verifies the 12 deterministic compatibility fixtures under `TestSkins/CompatCorpus`
/// covering clock, string formatting, local images, progress bars, overlapping coordinates,
/// nested includes, variable precedence, resource paths, update cadence, refresh, user actions,
/// and multi-variant skins sharing `@Resources`.
func runCompatCorpusTests(_ t: TestRunner) {
    let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // DesksetSelfTest
        .deletingLastPathComponent() // Sources
        .deletingLastPathComponent() // repo root
    let corpusRoot = repoRoot.appendingPathComponent("TestSkins", isDirectory: true)
    let fixedDate = ISO8601DateFormatter().date(from: "2026-11-29T09:41:00Z")!
    let utc = TimeZone(identifier: "UTC")!

    func loadFixture(_ relPath: String, tickOffset: @escaping () -> TimeInterval = { 0 }) throws -> Skin {
        let iniURL = corpusRoot.appendingPathComponent("CompatCorpus/\(relPath)")
        let folderParts = relPath.split(separator: "/").dropLast()
        let config = (["CompatCorpus"] + folderParts.map(String.init)).joined(separator: "\\")
        let skin = Skin(
            config: config,
            fileURL: iniURL,
            skinsDirectory: corpusRoot,
            system: FakeSystem(),
            host: nil
        )
        skin.skinClock = SkinClock(
            now: { fixedDate.addingTimeInterval(tickOffset()) },
            uptime: { 3600 },
            timeZone: { utc }
        )
        skin.random = SkinRandom(seed: 1)
        try skin.load()
        skin.update()
        return skin
    }

    t.suite("CompatCorpus: 12 fixtures load, update and evaluate deterministically") {
        // 01 Clock
        var clockStep: TimeInterval = 0
        let clock = try loadFixture("01-Clock/Clock.ini", tickOffset: { clockStep })
        t.equal((clock.meter(named: "MeterClock") as? StringMeter)?.text, "09:41:00")
        t.equal((clock.meter(named: "MeterDate") as? StringMeter)?.text, "2026-11-29")
        clockStep = 5
        clock.update()
        t.equal((clock.meter(named: "MeterClock") as? StringMeter)?.text, "09:41:05")

        // 02 String formatting
        let str = try loadFixture("02-String/String.ini")
        t.equal((str.meter(named: "MeterHeader") as? StringMeter)?.text, "DESKSET STRING")
        t.equal((str.meter(named: "MeterFormatted") as? StringMeter)?.text, "Score: 42.6 pts")

        // 03 Local image & case-insensitive path
        let img = try loadFixture("03-LocalImage/LocalImage.ini")
        guard let badge = img.meter(named: "MeterBadge") as? ImageMeter else {
            return t.check(false, "MeterBadge missing")
        }
        t.check(FileManager.default.fileExists(atPath: badge.imagePath ?? ""), "Badge.png resolved case-insensitively")
        t.equal(badge.frame.x, 16)
        t.equal(badge.frame.y, 24)
        t.equal(badge.frame.width, 32)
        t.equal(badge.frame.height, 32)

        // 04 Progress bars (0%, 50%, 100%)
        let bar = try loadFixture("04-ProgressBar/ProgressBar.ini")
        t.close(bar.measure(named: "MeasureMin")?.relativeValue ?? -1, 0.0)
        t.close(bar.measure(named: "MeasureMid")?.relativeValue ?? -1, 0.5)
        t.close(bar.measure(named: "MeasureMax")?.relativeValue ?? -1, 1.0)

        // 05 Overlapping coordinates + relative r positioning
        let overlap = try loadFixture("05-OverlapCoords/OverlapCoords.ini")
        let baseBox = overlap.meter(named: "MeterBaseBox")
        let overBox = overlap.meter(named: "MeterOverlayBox")
        let overText = overlap.meter(named: "MeterOverlayText") as? StringMeter
        t.equal(baseBox?.frame.x, 16)
        t.equal(overBox?.frame.x, 56)
        t.equal(overText?.frame.x, 64)
        t.equal(overText?.frame.y, 46)
        t.equal(overText?.text, "OVERLAP")

        // 06 Nested @Include (3 levels)
        let nested = try loadFixture("06-NestedInclude/NestedInclude.ini")
        t.equal((nested.meter(named: "MeterTop") as? StringMeter)?.text, "TOP:FROM_COMMON")
        t.equal((nested.meter(named: "MeterFromA") as? StringMeter)?.text, "A:ALPHA")
        t.equal((nested.meter(named: "MeterFromB") as? StringMeter)?.text, "B:BETA")
        t.equal(nested.sources.location(section: "MeterFromB", key: "Text")?.file.lastPathComponent, "LevelB.inc")

        // 07 Variable override precedence
        let overrideSkin = try loadFixture("07-VariableOverride/VariableOverride.ini")
        t.equal((overrideSkin.meter(named: "MeterResult") as? StringMeter)?.text, "FROM_COMMON|MAIN_WINS")
        overrideSkin.execute("[!SetVariable OverrideVar RUNTIME_SET]", from: nil)
        t.equal(overrideSkin.inspectedVariables().first { $0.name.lowercased() == "overridevar" }?.current, "RUNTIME_SET")

        // 08 Resource paths (relative ..\ + case-insensitive BADGE.PNG)
        let resPaths = try loadFixture("08-ResourcePaths/ResourcePaths.ini")
        t.equal((resPaths.meter(named: "MeterLabel") as? StringMeter)?.text, "FROM_COMMON")
        guard let resIcon = resPaths.meter(named: "MeterIcon") as? ImageMeter else {
            return t.check(false, "MeterIcon missing")
        }
        t.check(FileManager.default.fileExists(atPath: resIcon.imagePath ?? ""), "BADGE.PNG resolved to Badge.png")

        // 09 Update cadence (UpdateDivider 1, 2, -1; Calc Counter starts at 0 on first update)
        let cadence = try loadFixture("09-UpdateCadence/UpdateCadence.ini")
        t.equal((cadence.meter(named: "MeterCadence") as? StringMeter)?.text, "E:0 H:0 O:0")
        cadence.update()
        t.equal((cadence.meter(named: "MeterCadence") as? StringMeter)?.text, "E:1 H:0 O:0")
        cadence.update()
        t.equal((cadence.meter(named: "MeterCadence") as? StringMeter)?.text, "E:2 H:2 O:0")

        // 10 Refresh & OnRefreshAction
        let refresh = try loadFixture("10-RefreshState/RefreshState.ini")
        t.equal((refresh.meter(named: "MeterStatus") as? StringMeter)?.text, "STATE:READY")

        // 11 User Actions (LeftMouseUpAction)
        let actions = try loadFixture("11-UserActions/UserActions.ini")
        t.equal((actions.meter(named: "MeterTarget") as? StringMeter)?.text, "IDLE")
        if let btn = actions.meter(named: "MeterButton"), let act = btn.mouseActions[.leftUp] {
            actions.execute(act, from: btn)
        } else {
            t.check(false, "MeterButton missing LeftMouseUpAction")
        }
        t.equal((actions.meter(named: "MeterTarget") as? StringMeter)?.text, "CLICKED")

        // 12 Multi-variant sharing @Resources
        let small = try loadFixture("12-MultiVariant/Small.ini")
        let large = try loadFixture("12-MultiVariant/Large.ini")
        t.equal(small.width, 160)
        t.equal(large.width, 260)
        t.equal((small.meter(named: "MeterVariant") as? StringMeter)?.text, "VARIANT:SMALL")
        t.equal((large.meter(named: "MeterVariant") as? StringMeter)?.text, "VARIANT:LARGE")
        t.equal((small.meter(named: "MeterTime") as? StringMeter)?.text, "09:41")
        t.equal((large.meter(named: "MeterTime") as? StringMeter)?.text, "09:41:00")
    }
}
