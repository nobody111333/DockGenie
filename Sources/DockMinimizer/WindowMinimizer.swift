import ApplicationServices
import AppKit
import CoreGraphics

/// 前台判断 + AX 原生最小化（genie 动画）
enum WindowMinimizer {
    /// 最小化某应用「当前激活」的一个窗口（优先 AXMainWindow，取不到则退回第一个可见窗口）。
    /// 一次只最小化一个：app 保持前台，用户可连续点击 Dock 图标逐个最小化所有窗口。
    /// - Returns: 最小化后该应用是否还有可见（非最小化）窗口
    static func minimizeOneWindow(of app: NSRunningApplication) -> Bool {
        let axApp = AXUIElementCreateApplication(app.processIdentifier)

        // 优先：当前激活窗口（main window = 用户正在看的那个）
        // 注意：AXUIElement 是 CFTypeRef 的 typedef，必须用 CFGetTypeID 验证，
        // 否则某些 app 无 main window 时返回的非法值会被当作窗口使用
        if let main = axApp.attribute(kAXMainWindowAttribute),
           CFGetTypeID(main) == AXUIElementGetTypeID() {
            let mainElement = main as! AXUIElement
            let isMinimized = mainElement.attribute(kAXMinimizedAttribute) as? Bool ?? false
            if !isMinimized {
                AXUIElementSetAttributeValue(mainElement, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
                return hasVisibleWindows(app)
            }
        }

        // 兜底：main window 不可用或已最小化 → 第一个非最小化窗口
        if let windows = axApp.attribute(kAXWindowsAttribute) as? [AXUIElement] {
            for window in windows where !(window.attribute(kAXMinimizedAttribute) as? Bool ?? false) {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
                return hasVisibleWindows(app)
            }
        }

        return false
    }

    /// 恢复某应用的全部最小化窗口（取消 kAXMinimizedAttribute，与点击 Dock 恢复同路径）
    static func restoreAllWindows(of app: NSRunningApplication) {
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        guard let windows = axApp.attribute(kAXWindowsAttribute) as? [AXUIElement] else { return }
        for window in windows {
            if window.attribute(kAXMinimizedAttribute) as? Bool ?? false {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            }
        }
    }

    /// 该应用是否「有窗口且全部已最小化」（区别于 0 窗口：0 窗口不接管，放行原生）
    /// 可见性判断用 CGWindowList（WindowServer 权威数据）：AX 的 kAXMinimizedAttribute
    /// 读取不可靠（2026-08-11 实测：已最小化窗口仍报可见 → 误接管 → 「先最大化再最小化」闪烁）
    static func allMinimized(_ app: NSRunningApplication) -> Bool {
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        guard let windows = axApp.attribute(kAXWindowsAttribute) as? [AXUIElement],
              !windows.isEmpty else { return false }
        return !hasVisibleWindows(app)
    }

    /// 判断某应用是否为当前最前台应用
    static func isFrontmost(_ app: NSRunningApplication) -> Bool {
        guard let frontmost = NSWorkspace.shared.frontmostApplication else { return false }
        return app.processIdentifier == frontmost.processIdentifier
    }

    /// 该应用是否还有可见（非最小化）窗口。
    /// 用 CGWindowList(.optionOnScreenOnly) + layer==0 过滤：最小化/隐藏/其他 Space 的
    /// 窗口都不在屏幕上，WindowServer 数据无 AX 缓存问题（2026-08-11 实测修复）
    static func hasVisibleWindows(_ app: NSRunningApplication) -> Bool {
        guard let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        let pid = app.processIdentifier
        return info.contains { window in
            (window[kCGWindowOwnerPID as String] as? Int32) == pid
                && (window[kCGWindowLayer as String] as? Int32) == 0
        }
    }

    /// 把前台让回 Finder（桌面），清掉残留的 app 菜单栏
    static func activateFinder() {
        let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
        finder?.activate()
    }
}
