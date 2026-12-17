import DesksetCore
import Foundation

struct LayoutSaveOptions: Equatable {
    var empty = false
    var excludeUnloaded = false
    var includeWallpaper = false
}

struct LayoutState {
    var skins: [String: SkinState]
    var order: [String]
    var rainmeterOptions: [String: String] = [:]
    var trayMeasureOptions: [String: String]? = nil

    /// Ordinary layouts retain selected existing settings. Loading the automatic backup bypasses this merge.
    func preservingSettings(from previous: LayoutState) -> LayoutState {
        var result = self
        var target = LayoutStateCodec.section("Rainmeter", options: rainmeterOptions)
        let old = LayoutStateCodec.section("Rainmeter", options: previous.rainmeterOptions)
        for key in ["SkinPath", "ConfigEditor", "DisableVersionCheck", "DisableAutoUpdate", "Language",
                    "UITheme", "NormalStayDesktop", "SelectedColor", "HardwareAcceleration",
                    "DefaultZoom", "ForceDefaultZoom"] {
            if let value = old[key], !value.isEmpty { target.setValue(value, forKey: key) }
        }
        // Logging remains local even when its key is absent and its effective value is the default 0.
        if let logging = old["Logging"] { target.setValue(logging, forKey: "Logging") }
        else { target.removeValue(forKey: "Logging") }
        for key in ["TrayExecuteM", "TrayExecuteR", "TrayExecuteDM", "TrayExecuteDR"] {
            if (target[key] ?? "").isEmpty, let value = old[key], !value.isEmpty {
                target.setValue(value, forKey: key)
            }
        }
        result.rainmeterOptions = LayoutStateCodec.options(in: target)
        return result
    }
}

/// The state.json representation stays private to the app; saved layouts use Rainmeter's documented INI keys.
/// https://docs.rainmeter.net/manual/settings/skin-sections/
enum LayoutStateCodec {
    /// Keep a stable alphabetical variant order for layout indices across scans.
    static func variants(in config: SkinConfig) -> [String] {
        config.files.sorted(by: alphabeticallyBefore)
    }

    static func capture(_ data: AppStateData, library: [SkinConfig], options: LayoutSaveOptions) -> IniDocument {
        guard !options.empty else { return IniDocument(sections: []) }
        var result = IniDocument(sections: [section("Rainmeter", options: data.rainmeterOptions)])
        if let options = data.trayMeasureOptions { result.sections.append(section("TrayMeasure", options: options)) }
        for (config, state) in data.orderedConfigs {
            var section = IniSection(name: config, entries: state.layoutOptions.keys.sorted(by: alphabeticallyBefore)
                .map { IniEntry(key: $0, value: state.layoutOptions[$0]!) })
            func set(_ key: String, _ value: String) { section.setValue(value, forKey: key) }
            func flag(_ key: String, _ value: Bool) { set(key, value ? "1" : "0") }
            let files = library.first { $0.name.caseInsensitiveCompare(config) == .orderedSame }.map(variants) ?? []
            let currentIndex = files.firstIndex { $0.caseInsensitiveCompare(state.file) == .orderedSame }.map { $0 + 1 }
            // Preserve imported text unless activation changed or the installed variant now has a different index.
            if state.activeVariant == nil || (state.active && currentIndex != nil && currentIndex != state.activeVariant) {
                var active = 0
                if state.active {
                    active = currentIndex ?? state.activeVariant ?? 1
                }
                set("Active", String(active))
            }
            if options.excludeUnloaded && section["Active"] == "0" { continue }
            set("WindowX", state.windowX ?? number(state.x ?? 0))
            set("WindowY", state.windowY ?? number(state.y ?? 0))
            set("AnchorX", state.anchorX ?? "0")
            set("AnchorY", state.anchorY ?? "0")
            set("AlwaysOnTop", String(state.alwaysOnTop))
            flag("Draggable", state.draggable)
            flag("ClickThrough", state.clickThrough)
            flag("KeepOnScreen", state.keepOnScreen)
            flag("SnapEdges", state.snapEdges)
            flag("SavePosition", state.savePosition)
            flag("StartHidden", state.startHidden)
            flag("AutoSelectScreen", state.autoSelectScreen)
            set("AlphaValue", String(state.alphaValue))
            set("LoadOrder", String(state.loadOrder))
            set("FadeDuration", String(state.fadeDuration))
            set("OnHover", String(state.onHover))
            if let group = state.group { set("Group", group) }
            if let group = state.dragGroup { set("DragGroup", group) }
            // Zoom is the native Rainmeter 5.0 percentage. Do not invent a ZoomFactor layout key.
            if let percent = state.zoomOverridePercent {
                if let expr = state.zoomExpression, state.zoomExpressionPercent == percent {
                    set("Zoom", expr)
                } else {
                    set("Zoom", String(percent))
                }
            } else {
                section.entries.removeAll { $0.key.caseInsensitiveCompare("Zoom") == .orderedSame }
            }
            result.sections.append(section)
        }
        return result
    }

    static func decode(_ document: IniDocument, library: [SkinConfig],
                       screens: [SkinScreen]? = nil) -> LayoutState {
        let resolvedScreens = screens ?? EnvironmentStore.shared.environment(windowFrame: nil).screens
        var result = LayoutState(skins: [:], order: [])
        if let section = document.section(named: "Rainmeter") { result.rainmeterOptions = options(in: section) }
        if let section = document.section(named: "TrayMeasure") { result.trayMeasureOptions = options(in: section) }
        for section in document.sections {
            guard section.name.caseInsensitiveCompare("Rainmeter") != .orderedSame,
                  section.name.caseInsensitiveCompare("TrayMeasure") != .orderedSame else { continue }
            let config = SkinLibrary.normalizedConfigName(section.name)
            // Config names are relative paths under Skins, never absolute paths or parent traversals.
            let parts = config.split(separator: "\\", omittingEmptySubsequences: false)
            guard !parts.isEmpty, parts.allSatisfy({ LayoutStore.isValidName(String($0)) }),
                  !result.order.contains(where: { $0.caseInsensitiveCompare(config) == .orderedSame }) else { continue }
            func value(_ key: String) -> Double? {
                section[key].flatMap { evaluateConfigNumber($0, screens: resolvedScreens) }
                    .flatMap { $0.isFinite ? $0 : nil }
            }
            func integer(_ key: String, _ fallback: Int, range: ClosedRange<Double>) -> Int {
                value(key).map { Int(min(max($0.rounded(.towardZero), range.lowerBound), range.upperBound)) } ?? fallback
            }
            func flag(_ key: String, _ fallback: Bool) -> Bool { value(key).map { $0 != 0 } ?? fallback }
            let active = max(0, configInteger(section["Active"], screens: resolvedScreens))
            let files = library.first { $0.name.caseInsensitiveCompare(config) == .orderedSame }.map(variants) ?? []
            var state = SkinState(file: active > 0 && active <= files.count ? files[active - 1] : "")
            state.active = active > 0
            state.activeVariant = active
            state.windowX = section["WindowX"] ?? "0"
            state.windowY = section["WindowY"] ?? "0"
            state.anchorX = section["AnchorX"] ?? "0"
            state.anchorY = section["AnchorY"] ?? "0"
            state.group = section["Group"]
            state.dragGroup = section["DragGroup"]
            for entry in section.entries { state.layoutOptions[entry.key] = entry.value }
            state.alwaysOnTop = integer("AlwaysOnTop", 0, range: -2...2)
            state.draggable = flag("Draggable", true)
            state.clickThrough = flag("ClickThrough", false)
            state.keepOnScreen = flag("KeepOnScreen", true)
            state.snapEdges = flag("SnapEdges", true)
            state.savePosition = flag("SavePosition", true)
            state.startHidden = flag("StartHidden", false)
            state.autoSelectScreen = flag("AutoSelectScreen", false)
            state.alphaValue = integer("AlphaValue", 255, range: 0...255)
            state.loadOrder = configInteger(section["LoadOrder"], screens: resolvedScreens)
            state.fadeDuration = integer("FadeDuration", 250, range: 0...Double(SkinState.maxFadeDuration))
            state.onHover = integer("OnHover", 0, range: 0...3)
            if let rawZoom = section["Zoom"] {
                let pct = min(max(configInteger(rawZoom, fallback: 100, screens: resolvedScreens), 10), 500)
                state.zoomOverridePercent = pct
                let trimmedZoom = rawZoom.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmedZoom.hasPrefix("(") {
                    state.zoomExpression = rawZoom
                    state.zoomExpressionPercent = pct
                }
            }
            result.skins[config] = state
            result.order.append(config)
        }
        return result
    }

    static func alphabeticallyBefore(_ a: String, _ b: String) -> Bool {
        let result = a.compare(b, options: [.caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        return result == .orderedSame ? a < b : result == .orderedAscending
    }

    fileprivate static func section(_ name: String, options: [String: String]) -> IniSection {
        IniSection(name: name, entries: options.keys.sorted(by: alphabeticallyBefore)
            .map { IniEntry(key: $0, value: options[$0]!) })
    }

    fileprivate static func options(in section: IniSection) -> [String: String] {
        section.entries.reduce(into: [:]) { $0[$1.key] = $1.value }
    }

    /// Integer settings use a decimal prefix, or a parenthesized formula truncated toward zero (with primary-display
    /// built-in variables such as `[$DisplayW]` and `#SCREENAREAWIDTH#`).
    static func configInteger(_ value: String?, fallback: Int = 0, screens: [SkinScreen]? = nil) -> Int {
        guard let value else { return fallback }
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let number: Double?
        if text.hasPrefix("(") {
            number = evaluateConfigNumber(text, screens: screens)
        } else {
            let bytes = Array(text.utf8)
            var end = bytes.first == 0x2B || bytes.first == 0x2D ? 1 : 0
            let start = end
            while end < bytes.count, bytes[end] >= 0x30, bytes[end] <= 0x39 { end += 1 }
            guard end > start else { return fallback }
            number = Double(String(decoding: bytes[..<end], as: UTF8.self))
            if let number, number < Double(Int32.min) || number > Double(Int32.max) { return fallback }
        }
        guard let number, number.isFinite else { return fallback }
        return Int(min(max(number.rounded(.towardZero), Double(Int32.min)), Double(Int32.max)))
    }

    /// Evaluates a numeric setting or parenthesized formula in `Rainmeter.ini`, resolving primary-display variables
    /// (`[$DisplayW]`, `$DisplayW`, `#SCREENAREAWIDTH#`, `#WORKAREAWIDTH#`, etc.).
    static func evaluateConfigNumber(_ raw: String, screens: [SkinScreen]? = nil) -> Double? {
        let list: [SkinScreen] = {
            let candidate = screens ?? EnvironmentStore.shared.environment(windowFrame: nil).screens
            return candidate.isEmpty
                ? [SkinScreen(area: SkinRect(width: 1920, height: 1080),
                              workArea: SkinRect(width: 1920, height: 1080))]
                : candidate
        }()
        let expanded = expandDisplayTokens(raw, screens: list)
        return Formula.number(expanded) { name in
            displayVariableValue(name, screens: list)
        }
    }

    private static func expandDisplayTokens(_ text: String, screens: [SkinScreen]) -> String {
        guard text.contains("#") || text.contains("[") else { return text }
        var out = ""
        out.reserveCapacity(text.count)
        var i = text.startIndex
        while i < text.endIndex {
            if text[i] == "#" {
                let after = text.index(after: i)
                if let end = text[after...].firstIndex(of: "#"),
                   let v = displayVariableValue(String(text[after..<end]), screens: screens) {
                    out.append(NumberFormatting.plain(v, maxDecimals: 6))
                    i = text.index(after: end)
                    continue
                }
            } else if text[i] == "[" {
                let after = text.index(after: i)
                if let end = text[after...].firstIndex(of: "]"),
                   let v = displayVariableValue(String(text[after..<end]), screens: screens) {
                    out.append(NumberFormatting.plain(v, maxDecimals: 6))
                    i = text.index(after: end)
                    continue
                }
            }
            out.append(text[i])
            i = text.index(after: i)
        }
        return out
    }

    static func displayVariableValue(_ rawName: String, screens: [SkinScreen]) -> Double? {
        let trimmed = rawName.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !screens.isEmpty else { return nil }
        let base: String
        let monitorIndex: Int?
        if let at = trimmed.lastIndex(of: "@") {
            let suffix = trimmed[trimmed.index(after: at)...]
            guard let n = Int(suffix), n >= 0 else { return nil }
            monitorIndex = n
            base = String(trimmed[..<at]).lowercased()
        } else {
            monitorIndex = nil
            base = trimmed.lowercased()
        }
        let primary = screens[0]
        let virtualArea: SkinRect = {
            var minX = primary.area.x, minY = primary.area.y
            var maxX = primary.area.x + primary.area.width
            var maxY = primary.area.y + primary.area.height
            for s in screens.dropFirst() {
                minX = min(minX, s.area.x)
                minY = min(minY, s.area.y)
                maxX = max(maxX, s.area.x + s.area.width)
                maxY = max(maxY, s.area.y + s.area.height)
            }
            return SkinRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        }()
        let targetScreen: SkinScreen = {
            guard let idx = monitorIndex, idx >= 1 else { return primary }
            return idx <= screens.count ? screens[idx - 1] : primary
        }()
        let targetArea = (monitorIndex == 0) ? virtualArea : targetScreen.area
        let targetWork = (monitorIndex == 0) ? virtualArea : targetScreen.workArea
        switch base {
        case "$displayx", "displayx", "screenareax": return targetArea.x
        case "$displayy", "displayy", "screenareay": return targetArea.y
        case "$displayw", "displayw", "screenareawidth": return targetArea.width
        case "$displayh", "displayh", "screenareaheight": return targetArea.height
        case "$displayworkareax", "displayworkareax", "workareax": return targetWork.x
        case "$displayworkareay", "displayworkareay", "workareay": return targetWork.y
        case "$displayworkareaw", "displayworkareaw", "workareawidth": return targetWork.width
        case "$displayworkareah", "displayworkareah", "workareaheight": return targetWork.height
        case "pworkareax": return primary.workArea.x
        case "pworkareay": return primary.workArea.y
        case "pworkareawidth": return primary.workArea.width
        case "pworkareaheight": return primary.workArea.height
        case "vscreenareax": return virtualArea.x
        case "vscreenareay": return virtualArea.y
        case "vscreenareawidth": return virtualArea.width
        case "vscreenareaheight": return virtualArea.height
        case "$displaydpifactor", "displaydpifactor": return targetScreen.dpiFactor
        case "$displaydpi", "displaydpi": return (96.0 * targetScreen.dpiFactor).rounded()
        case "monitors", "$displaycount", "displaycount": return Double(screens.count)
        default: return nil
        }
    }

    private static func number(_ value: Double) -> String {
        if value.isFinite, value >= Double(Int32.min), value <= Double(Int32.max), value.rounded() == value {
            return String(Int(value))
        }
        return value.isFinite ? String(value) : "0"
    }
}

extension AppStateData {
    /// Old state files have no stored section order; append those configs in a deterministic order.
    var orderedConfigs: [(config: String, state: SkinState)] {
        var result: [(config: String, state: SkinState)] = []
        var seen = Set<String>()
        let keys = skins.keys.sorted(by: LayoutStateCodec.alphabeticallyBefore)
        for requested in skinOrder {
            guard let key = keys.first(where: { $0.caseInsensitiveCompare(requested) == .orderedSame }),
                  seen.insert(key.lowercased()).inserted, let state = skins[key] else { continue }
            result.append((key, state))
        }
        for key in keys where seen.insert(key.lowercased()).inserted {
            if let state = skins[key] { result.append((key, state)) }
        }
        return result
    }
}
