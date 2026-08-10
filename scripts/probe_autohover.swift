// 自动悬停测试：把鼠标移动到 Dock 图标区域，轮询 selectedChildren
import Cocoa
import ApplicationServices
import CoreGraphics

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

// 1. 拿 AXList frame（AX 坐标：左下原点）
guard let frameValue = attr(list, "AXFrame") else {
    print("拿不到 AXFrame"); exit(1)
}
let axFrame = frameValue as! AXValue
var frame = CGRect.zero
AXValueGetValue(axFrame, .cgRect, &frame)
print("AXList frame (AX坐标): \(frame)")

// AX 坐标 → 全局坐标（CGEvent 左上原点）
let screenH = CGDisplayBounds(CGMainDisplayID()).height
let targetX = frame.midX
let targetY = screenH - frame.midY
print("目标位置: (\(targetX), \(targetY))，屏幕高 \(screenH)")

// 2. 记录当前鼠标位置
let cur = CGEvent(source: nil)?.location ?? .zero

// 3. 移动鼠标到 Dock 中央
let move = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: targetX, y: targetY), mouseButton: .left)
move?.post(tap: .cghidEventTap)
print("已移动鼠标到 Dock，开始轮询 6 秒…")
print("------------------------------------------------")

let start = Date()
var lastDesc = ""
while Date().timeIntervalSince(start) < 6 {
    var current: [String] = []
    if let sel = attr(list, kAXSelectedChildrenAttribute) as? [AXUIElement] {
        for s in sel {
            let title = (attr(s, kAXTitleAttribute) as? String) ?? "-"
            let url = (attr(s, kAXURLAttribute) as? URL)?.absoluteString ?? "-"
            current.append("\(title) (\(url))")
        }
    }
    let desc = current.isEmpty ? "🈳 无悬停" : "🖱️ 悬停: " + current.joined(separator: " | ")
    if desc != lastDesc {
        print("[\(String(format: "%.1f", Date().timeIntervalSince(start)))s] \(desc)")
        lastDesc = desc
    }
    usleep(100_000)
}
print("------------------------------------------------")

// 4. 移回原位
let restore = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: cur, mouseButton: .left)
restore?.post(tap: .cghidEventTap)
print("已移回原位")
