// 悬停测试 v2：CGWarpMouseCursorPosition 移动 + 同时监控 AXList.selectedChildren 和 AXDockItem.AXSelected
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

// 拿到一个正在运行的 app 的图标位置（比如 Google Chrome，索引 9）
func dockItemFrame(_ item: AXUIElement) -> CGRect? {
    guard let fv = attr(item, "AXFrame") else { return nil }
    let axFrame = fv as! AXValue
    var frame = CGRect.zero
    AXValueGetValue(axFrame, .cgRect, &frame)
    return frame
}

let chromeIndex = items.firstIndex { ((attr($0, kAXTitleAttribute) as? String) ?? "").contains("Chrome") } ?? 9
let chrome = items[chromeIndex]
let title = (attr(chrome, kAXTitleAttribute) as? String) ?? "?"
guard let frame = dockItemFrame(chrome) else { print("拿不到图标 frame"); exit(1) }
print("目标图标: \(title), frame(AX坐标): \(frame)")

let screenH = CGDisplayBounds(CGMainDisplayID()).height
let target = CGPoint(x: frame.midX, y: screenH - frame.midY)
print("目标全局坐标: (\(target.x), \(target.y))")

// 记录当前位置
let cur = NSEvent.mouseLocation
let curCG = CGPoint(x: cur.x, y: screenH - cur.y)

// 移动鼠标（Warp 方式）
CGWarpMouseCursorPosition(target)
print("已移动，轮询 5 秒（同时监控 AXSelected）…")
print("------------------------------------------------")

let start = Date()
var lastSel = ""
var lastSelectedItems: [String] = []
while Date().timeIntervalSince(start) < 5 {
    // 监控 AXList.selectedChildren
    var selDesc = "🈳"
    if let sel = attr(list, kAXSelectedChildrenAttribute) as? [AXUIElement], !sel.isEmpty {
        selDesc = "🖱️ selectedChildren: " + sel.map { (attr($0, kAXTitleAttribute) as? String) ?? "-" }.joined(separator: ", ")
    }
    // 监控每个 item 的 AXSelected
    var selectedItems: [String] = []
    for item in items {
        if (attr(item, kAXSelectedAttribute) as? Bool) == true {
            selectedItems.append((attr(item, kAXTitleAttribute) as? String) ?? "-")
        }
    }
    let itemsDesc = selectedItems.isEmpty ? "🈳" : "⭐ AXSelected: " + selectedItems.joined(separator: ", ")
    if selDesc != lastSel || selectedItems != lastSelectedItems {
        print("[\(String(format: "%.1f", Date().timeIntervalSince(start)))s] \(selDesc) | \(itemsDesc)")
        lastSel = selDesc
        lastSelectedItems = selectedItems
    }
    usleep(100_000)
}
print("------------------------------------------------")

// 移回原位
CGWarpMouseCursorPosition(curCG)
print("已移回原位")
