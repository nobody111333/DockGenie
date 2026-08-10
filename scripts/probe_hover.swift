// 悬停监听测试：15 秒内轮询 AXList.selectedChildren
// 用法：运行后把鼠标移到 Dock 图标上停留几秒，再移开
import Cocoa
import ApplicationServices

let dockPID = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier ?? 0
let axApp = AXUIElementCreateApplication(dockPID)

func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
    var ref: CFTypeRef?
    return AXUIElementCopyAttributeValue(el, name as CFString, &ref) == .success ? ref : nil
}

guard let children = attr(axApp, kAXChildrenAttribute) as? [AXUIElement],
      let list = children.first else {
    print("找不到 AXList"); exit(1)
}

let start = Date()
var lastDesc = ""
print("⏳ 监听 15 秒，请把鼠标移到 Dock 图标上停留几秒…")
print("------------------------------------------------")
while Date().timeIntervalSince(start) < 60 {
    var current: [String] = []
    if let sel = attr(list, kAXSelectedChildrenAttribute) as? [AXUIElement] {
        for s in sel {
            let title = (attr(s, kAXTitleAttribute) as? String) ?? "-"
            let url = (attr(s, kAXURLAttribute) as? URL)?.absoluteString ?? (attr(s, kAXURLAttribute) as? String) ?? "-"
            current.append("\(title) (\(url))")
        }
    }
    let desc = current.isEmpty ? "🈳 无悬停" : "🖱️ 悬停: " + current.joined(separator: " | ")
    if desc != lastDesc {
        let elapsed = String(format: "%.1f", Date().timeIntervalSince(start))
        print("[\(elapsed)s] \(desc)")
        lastDesc = desc
    }
    usleep(100_000) // 100ms 轮询
}
print("------------------------------------------------")
print("监听结束。")
