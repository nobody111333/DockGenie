// Dock AX 探测脚本
// 验证 macOS 26 Tahoe 下 Dock 的辅助功能树结构：
// 1. 辅助功能权限状态
// 2. Dock 进程 AX 树（children / selectedChildren 悬停识别）
// 3. frontmost application 判断
import Cocoa
import ApplicationServices

// ---------- 1. 权限检查 ----------
let trusted = AXIsProcessTrusted()
print("=== 辅助功能权限 ===")
print("AXIsProcessTrusted: \(trusted)")
if !trusted {
    print("⚠️ 未授权辅助功能。运行: sudo osascript -e 'tell app \"System Events\" to set UI elements enabled'")
    print("或去 系统设置 → 隐私与安全性 → 辅助功能 里给终端授权")
    print("（如果已授权给终端，可能需要授权给执行此脚本的进程）")
}

// ---------- 2. Dock 进程 ----------
print("\n=== Dock 进程 ===")
let dockApps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
guard let dock = dockApps.first else {
    print("❌ 找不到 Dock 进程")
    exit(1)
}
let dockPID = dock.processIdentifier
print("Dock PID: \(dockPID)")

// ---------- 3. AX 树 ----------
let axApp = AXUIElementCreateApplication(dockPID)

var childrenRef: CFTypeRef?
let childrenErr = AXUIElementCopyAttributeValue(axApp, kAXChildrenAttribute as CFString, &childrenRef)
print("\n=== Dock AX Children ===")
print("读取 children 错误码: \(childrenErr.rawValue) (\(childrenErr == .success ? "成功" : "失败"))")

if let children = childrenRef as? [AXUIElement] {
    print("Dock 子元素数量: \(children.count)")
    for (i, child) in children.prefix(25).enumerated() {
        var titleRef: CFTypeRef?
        var urlRef: CFTypeRef?
        var roleRef: CFTypeRef?
        AXUIElementCopyAttributeValue(child, kAXTitleAttribute as CFString, &titleRef)
        AXUIElementCopyAttributeValue(child, kAXURLAttribute as CFString, &urlRef)
        AXUIElementCopyAttributeValue(child, kAXRoleAttribute as CFString, &roleRef)
        let title = titleRef as? String ?? "-"
        let url = urlRef as? String ?? "-"
        let role = roleRef as? String ?? "-"
        print("  [\(i)] role=\(role) title=\(title)")
        if url != "-" { print("        url=\(url)") }
    }
}

// ---------- 4. 悬停识别 ----------
print("\n=== AX SelectedChildren（悬停状态）===")
var selectedRef: CFTypeRef?
let selErr = AXUIElementCopyAttributeValue(axApp, kAXSelectedChildrenAttribute as CFString, &selectedRef)
print("读取 selectedChildren 错误码: \(selErr.rawValue) (\(selErr == .success ? "成功" : "失败"))")
if let selected = selectedRef as? [AXUIElement] {
    print("当前悬停/选中元素数量: \(selected.count)")
    for (i, el) in selected.enumerated() {
        var titleRef: CFTypeRef?
        var urlRef: CFTypeRef?
        AXUIElementCopyAttributeValue(el, kAXTitleAttribute as CFString, &titleRef)
        AXUIElementCopyAttributeValue(el, kAXURLAttribute as CFString, &urlRef)
        print("  [\(i)] title=\((titleRef as? String) ?? "-") url=\((urlRef as? String) ?? "-")")
    }
} else {
    print("⚠️ 没有悬停元素（现在没有鼠标悬停在 Dock 上，或该属性在新版 Dock 中已失效）")
}

// ---------- 5. 前台应用 ----------
print("\n=== 前台应用 ===")
if let front = NSWorkspace.shared.frontmostApplication {
    print("frontmost: \(front.localizedName ?? "-") (\(front.bundleIdentifier ?? "-"))")
} else {
    print("无前台应用")
}

print("\n探测完成。")
