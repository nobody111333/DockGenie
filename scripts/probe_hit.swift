// 验证方案 B：点击坐标 vs 每个 AXDockItem 的 AXFrame 包含判断
// 模拟鼠标点击 Chrome 图标位置，遍历所有图标 frame，看命中谁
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

struct ItemInfo {
    let title: String
    let frame: CGRect
}

// 1. 收集所有图标的 AXFrame（AX 坐标）
var infos: [ItemInfo] = []
for item in items {
    let title = (attr(item, kAXTitleAttribute) as? String) ?? "-"
    if let fv = attr(item, "AXFrame") {
        let axFrame = fv as! AXValue
        var frame = CGRect.zero
        AXValueGetValue(axFrame, .cgRect, &frame)
        infos.append(ItemInfo(title: title, frame: frame))
    }
}
print("=== 全部图标 frame（AX 坐标）===")
for info in infos {
    print("\(info.title): x=\(info.frame.origin.x) y=\(info.frame.origin.y) w=\(info.frame.width) h=\(info.frame.height)")
}

// 2. 模拟点击 Chrome：先算出它的 frame 中心（CG 坐标）
let screenH = CGDisplayBounds(CGMainDisplayID()).height
let chromeInfo = infos.first { $0.title.contains("Chrome") } ?? infos[0]
let cgPoint = CGPoint(x: chromeInfo.frame.midX, y: screenH - chromeInfo.frame.midY)
print("\n模拟点击位置（CG 全局坐标）: \(cgPoint)，目标: \(chromeInfo.title)")

// 3. 遍历判断命中（AX 坐标系内判断：点转回 AX 坐标）
let axPoint = CGPoint(x: cgPoint.x, y: screenH - cgPoint.y)
var hits: [String] = []
for info in infos {
    if info.frame.contains(axPoint) {
        hits.append(info.title)
    }
}
print("命中的图标: \(hits.isEmpty ? "🈳 无命中" : hits.joined(separator: ", "))")

// 4. 模拟点击边界位置（图标边缘 1px）验证容错
let edgePoint = CGPoint(x: chromeInfo.frame.minX + 1, y: screenH - (chromeInfo.frame.midY))
let axEdge = CGPoint(x: edgePoint.x, y: screenH - edgePoint.y)
var edgeHits: [String] = []
for info in infos {
    if info.frame.insetBy(dx: -2, dy: -2).contains(axEdge) { // 加 2px 容错
        edgeHits.append(info.title)
    }
}
print("边缘点击（含容错）: \(edgeHits.isEmpty ? "🈳" : edgeHits.joined(separator: ", "))")
