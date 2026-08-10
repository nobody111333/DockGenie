import AppKit
import Foundation

// ── 0. 运行模式 ────────────────────────────────
// --dry-run：只打印命中日志，不吞事件、不最小化（安全试跑）
let isDryRun = CommandLine.arguments.contains("--dry-run")

// ── 1. 辅助功能权限 ────────────────────────────
guard Permissions.isAccessibilityTrusted else {
    Permissions.requestAccessibility()
    print("""
    ⚠️ 需要「辅助功能」权限：
    1. 请前往 系统设置 → 隐私与安全性 → 辅助功能
    2. 勾选本程序（swift 运行方式下勾选终端/Terminal）
    3. 重新运行本程序
    """)
    exit(1)
}

// ── 2. 启动事件拦截 ────────────────────────────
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
    print("❌ 启动失败: \(error.localizedDescription)")
    exit(1)
}

print("""
DockMinimizer \(isDryRun ? "(dry-run 模式)" : "运行中")（Ctrl+C 退出）
行为：点击 Dock 上「当前前台应用」的图标 → 原生动画最小化
      其他应用图标 → 保持 macOS 原生行为
""")

RunLoop.main.run()
