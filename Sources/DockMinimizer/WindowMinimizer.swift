import ApplicationServices
import AppKit

/// 前台判断 + AX 原生最小化（genie 动画）
enum WindowMinimizer {
    /// 将某应用的所有可见窗口最小化，走系统原生 miniaturize 路径
    static func minimizeAllWindows(of app: NSRunningApplication) {
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        guard let windows = axApp.attribute(kAXWindowsAttribute) as? [AXUIElement] else { return }

        for window in windows {
            let isMinimized = window.attribute(kAXMinimizedAttribute) as? Bool ?? false
            guard !isMinimized else { continue }
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        }
    }

    /// 判断某应用是否为当前最前台应用
    static func isFrontmost(_ app: NSRunningApplication) -> Bool {
        guard let frontmost = NSWorkspace.shared.frontmostApplication else { return false }
        return app.processIdentifier == frontmost.processIdentifier
    }
}
