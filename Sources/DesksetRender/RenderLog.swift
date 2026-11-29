import DesksetCore
import Foundation

/// Optional log sink for DesksetRender diagnostics (font registration, drawing cache verification).
/// Hosts may attach their own logger; when unset, warnings are silently dropped so library consumers
/// do not write to files or stdout unexpectedly.
public enum RenderLog {
    private static let lock = NSLock()
    private static var handler: (@Sendable (_ message: String, _ level: SkinLogLevel, _ source: String?) -> Void)?

    public static func install(_ sink: (@Sendable (_ message: String, _ level: SkinLogLevel, _ source: String?) -> Void)?) {
        lock.lock()
        handler = sink
        lock.unlock()
    }

    package static func write(_ message: String, level: SkinLogLevel = .notice, source: String? = nil) {
        lock.lock()
        let sink = handler
        lock.unlock()
        sink?(message, level, source)
    }
}
