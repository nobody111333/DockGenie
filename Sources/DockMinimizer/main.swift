import AppKit
import Foundation
import os

// ── 统一日志（os.Logger，系统管理存储与轮转；Console.app / log stream 可见）──
// 用法：log stream --predicate 'subsystem == "local.alma.DockMinimizer"'
// 频率：仅启动 + 每次点击一条 info，量级极小，无需担心磁盘
let logger = Logger(subsystem: "local.alma.DockMinimizer", category: "main")

// ── 0. 运行模式 ────────────────────────────────
// --dry-run：只打印命中日志，不吞事件、不最小化（安全试跑）
let isDryRun = CommandLine.arguments.contains("--dry-run")

logger.info("🟢 DockGenie 启动（dry-run=\(isDryRun)）")
if !isDryRun {
    logger.notice("开始事件拦截（辅助功能权限已就绪）")
}

// ── 1. 辅助功能权限 ────────────────────────────
guard Permissions.isAccessibilityTrusted else {
    Permissions.requestAccessibility()
    // 菜单栏常驻程序无窗口，用弹窗告知用户
    let alert = NSAlert()
    alert.messageText = "需要「辅助功能」权限"
    alert.informativeText = "请在 系统设置 → 隐私与安全性 → 辅助功能 中勾选 DockGenie，然后重新打开。"
    alert.alertStyle = .warning
    alert.addButton(withTitle: "好")
    alert.runModal()
    exit(1)
}

// ── 2. 创建应用 + 菜单栏状态图标 ───────────────
let app = NSApplication.shared
app.setActivationPolicy(.accessory) // 无 Dock 图标、无窗口

let statusItem = NSStatusBar.system.statusItem(withLength: 24)
if let button = statusItem.button {
    button.image = makeStatusIcon()
    button.toolTip = "DockGenie：点击 Dock 中前台应用图标即可最小化"
}

/// 菜单栏图标：优先用 SF Symbol，找不到就手绘一个"窗口缩进"图标，保证一定有图
func makeStatusIcon() -> NSImage {
    let candidates = ["rectangle.compress.vertical", "arrow.down.to.line.compact", "arrow.down.to.line"]
    for name in candidates {
        if let img = NSImage(systemSymbolName: name, accessibilityDescription: "DockGenie") {
            img.isTemplate = true
            return img
        }
    }
    let img = NSImage(size: NSSize(width: 18, height: 18))
    img.lockFocus()
    NSColor.black.setStroke()
    NSColor.black.setFill()
    let rect = NSBezierPath(roundedRect: NSRect(x: 2, y: 5, width: 14, height: 9), xRadius: 2, yRadius: 2)
    rect.lineWidth = 1.5
    rect.stroke()
    let bar = NSBezierPath(roundedRect: NSRect(x: 4, y: 2.5, width: 10, height: 1.6), xRadius: 0.8, yRadius: 0.8)
    bar.fill()
    img.unlockFocus()
    img.isTemplate = true
    return img
}

let menu = NSMenu()

// ── 保底恢复：点 Dock 固定图标 → 重新弹出设置窗口 ──
// （菜单栏图标可能因 macOS 26 系统 bug 不显示，这是找回窗口的保底通道）
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings.show()
        return true
    }
}
let appDelegate = AppDelegate()
app.delegate = appDelegate

// 状态行（不可点击）
let stateItem = NSMenuItem(title: isDryRun
    ? "🟡 dry-run 模式（不实际最小化）"
    : "🟢 运行中：点击前台 app 的 Dock 图标即可最小化",
    action: nil, keyEquivalent: "")
stateItem.isEnabled = false
menu.addItem(stateItem)

menu.addItem(.separator())

// 退出
menu.addItem(NSMenuItem(title: "退出 DockGenie",
                        action: #selector(NSApplication.terminate(_:)),
                        keyEquivalent: "q"))
statusItem.menu = menu

// ── 3. 启动事件拦截 ────────────────────────────
let interceptor = DockClickInterceptor()
interceptor.onFrontmostDockClick = { app in
    let name = app.localizedName ?? "未知应用"
    if isDryRun {
        print("🎯 [dry-run] 命中前台应用: \(name)（未最小化，未吞事件）")
        logger.info("🎯 [dry-run] 命中前台应用: \(name)")
    } else {
        // 逐个最小化：一次只最小化当前激活窗口；app 保持前台，连续点击逐个最小化
        let stillVisible = WindowMinimizer.minimizeOneWindow(of: app)
        // 全部最小化完才把前台让回 Finder（避免菜单栏残留该 app 菜单）；
        // 还有剩余窗口时保持前台，否则第二次点击就变成"非前台拉前台"了
        if !stillVisible {
            WindowMinimizer.activateFinder()
        }
        print("🪄 最小化一个窗口: \(name)")
        logger.info("🪄 最小化一个窗口: \(name)（剩余可见=\(stillVisible)）")
    }
}

do {
    try interceptor.start()
} catch {
    logger.error("⚠️ 启动事件拦截失败: \(error.localizedDescription)")
    let alert = NSAlert()
    alert.messageText = "启动失败"
    alert.informativeText = error.localizedDescription
    alert.alertStyle = .critical
    alert.addButton(withTitle: "好")
    alert.runModal()
    exit(1)
}

// ── 4. 设置窗口 ───────────────────────────────
// 启动即显示设置窗口（状态 / 开关 / 退出），关闭窗口 = 隐藏到菜单栏（app 常驻）
let settings = SettingsWindowController()
settings.show()

// 菜单栏菜单补充「显示设置窗口」入口（在分隔线前插入）
let showItem = NSMenuItem(title: "显示设置窗口",
                          action: #selector(SettingsWindowController.showFromMenu),
                          keyEquivalent: "s")
showItem.target = settings
menu.insertItem(showItem, at: max(0, menu.items.count - 2))

print("DockGenie 运行中，关闭设置窗口即隐藏到菜单栏")
app.run()
