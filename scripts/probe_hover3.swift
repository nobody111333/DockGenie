// 悬停测试 v3：真实轨迹模拟（分步 mouseMoved 事件）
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
      let list = children.first,
      let items = attr(list, kAXChildrenAttribute) as? [AXUIElement] else {
    print("找不到 Dock 结构"); exit(1)
}

let chrome = items.first { ((attr($0, kAXTitleAttribute) as? String) ?? "").contains("Chrome") } ?? items[0]
let title = (attr(chrome, kAXTitleAttribute) as? String) ?? "?"
guard let fv = attr(chrome, "AXFrame") else { print("无 frame"); exit(1) }
let axFrame = fv as! AXValue
var frame = CGRect.zero
AXValueGetValue(axFrame, .cgRect, &frame)

let screenH = CGDisplayBounds(CGMainDisplayID()).height
let target = CGPoint(x: frame.midX, y: screenH - frame.midY)
let cur = CGEvent(source: nil)?.location ?? .zero
print("目标: \(title) @ \(target)")

// 模拟从目标上方 300px 处一步步移动到图标上（每步 8px）
func moveInSteps(from: CGPoint, to: CGPoint, steps: Int) {
    for i in 1...steps {
        let t = CGFloat(i) / CGFloat(steps)
        let p = CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t)
        let ev = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)
        ev?.post(tap: .cghidEventTap)
        usleep(12_000)
    }
}

let startPoint = CGPoint(x: target.x, y: target.y + 300)
moveInSteps(from: startPoint, to: target, steps: 40)
print("轨迹模拟完成，轮询 4 秒…")

let start = Date()
var lastSel = ""
var lastSelItems: [String] = []
while Date().timeIntervalSince(start) < 4 {
    var selDesc = "🈳"
    if let sel = attr(list, kAXSelectedChildrenAttribute) as? [AXUIElement], !sel.isEmpty {
        selDesc = sel.map { (attr($0, kAXTitleAttribute) as? String) ?? "-" }.joined(separator: ", ")
    }
    var selItems: [String] = []
    for item in items where (attr(item, kAXSelectedAttribute) as? Bool) == true {
        selItems.append((attr(item, kAXTitleAttribute) as? String) ?? "-")
    }
    if selDesc != lastSel || selItems != lastSelItems {
        print("[\(String(format: "%.1f", Date().timeIntervalSince(start)))s] selectedChildren=\(selDesc) | AXSelected=\(selItems.isEmpty ? "🈳" : selItems.joined(separator: ", "))")
        lastSel = selDesc
        lastSelItems = selItems
    }
    usleep(100_000)
}

// 移回原位
CGWarpMouseCursorPosition(cur)
print("完成")
