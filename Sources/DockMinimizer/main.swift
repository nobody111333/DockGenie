import AppKit
import Foundation

// ── 0. 运行模式 ────────────────────────────────
// --dry-run：只打印命中日志，不吞事件、不最小化（安全试跑）
let isDryRun = CommandLine.arguments.contains("--dry-run")

// ── 1. 辅助功能权限 ────────────────────────────
guard Permissions.isAccessibilityTrusted else {
    Permissions.requestAccessibility()
    // 菜单栏常驻程序无窗口，用弹窗告知用户
    let alert = NSAlert()
    alert.messageText = "需要「辅助功能」权限"
    alert.informativeText = "请在 系统设置 → 隐私与安全性 → 辅助功能 中勾选 DockMinimizer，然后重新打开。"
    alert.alertStyle = .warning
    alert.addButton(withTitle: "好")
    alert.runModal()
    exit(1)
}

// ── 2. 创建应用 + 菜单栏状态图标 ───────────────
let app = NSApplication.shared
app.setActivationPolicy(.accessory) // 无 Dock 图标、无窗口

let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
if let button = statusItem.button {
    let icon = NSImage(systemSymbolName: "rectangle.compress.vertical",
                       accessibilityDescription: "DockMinimizer")
    icon?.isTemplate = true // 菜单栏模板图标，自动适配深/浅色
    button.image = icon
    button.toolTip = "DockMinimizer：点击 Dock 中前台应用图标即可最小化"
}

let menu = NSMenu()

// 状态行（不可点击）
let stateItem = NSMenuItem(title: isDryRun
    ? "🟡 dry-run 模式（不实际最小化）"
    : "🟢 运行中：点击前台 app 的 Dock 图标即可最小化",
    action: nil, keyEquivalent: "")
stateItem.isEnabled = false
menu.addItem(stateItem)

menu.addItem(.separator())

// 退出
menu.addItem(NSMenuItem(title: "退出 DockMinimizer",
                        action: #selector(NSApplication.terminate(_:)),
                        keyEquivalent: "q"))
statusItem.menu = menu

// ── 3. 启动事件拦截 ────────────────────────────
let interceptor = DockClickInterceptor()
interceptor.onFrontmostDockClick = { app in
    let name = app.localizedName ?? "未知应用"
    if isDryRun {
        print("🎯 [dry-run] 命中前台应用: \(name)（未最小化，未吞事件）")
    } else {
        WindowMinimizer.minimizeAllWindows(of: app)
        // 最小化后把前台让回 Finder，避免菜单栏残留该 app 的菜单
        WindowMinimizer.activateFinder()
        print("🪄 最小化: \(name)")
    }
}

do {
    try interceptor.start()
} catch {
    let alert = NSAlert()
    alert.messageText = "启动失败"
    alert.informativeText = error.localizedDescription
    alert.alertStyle = .critical
    alert.addButton(withTitle: "好")
    alert.runModal()
    exit(1)
}

print("DockMinimizer \(isDryRun ? "(dry-run)" : "")运行中，退出请点菜单栏图标 → 退出")
app.run()
