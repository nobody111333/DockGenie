// Dock AX 树递归遍历
// 找出新版 Dock 中图标元素的位置和悬停识别属性
import Cocoa
import ApplicationServices

let dockPID = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier ?? 0
let axApp = AXUIElementCreateApplication(dockPID)

func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
    var ref: CFTypeRef?
    let err = AXUIElementCopyAttributeValue(el, name as CFString, &ref)
    return err == .success ? ref : nil
}

func strAttr(_ el: AXUIElement, _ name: String) -> String {
    return (attr(el, name) as? String) ?? "-"
}

// 递归打印，限制深度和数量防止刷屏
func walk(_ el: AXUIElement, depth: Int, maxDepth: Int, prefix: String = "") {
    guard depth <= maxDepth else { return }
    let role = strAttr(el, kAXRoleAttribute)
    let title = strAttr(el, kAXTitleAttribute)
    let url = strAttr(el, kAXURLAttribute)
    let indent = String(repeating: "  ", count: depth)
    var line = "\(indent)• role=\(role)"
    if title != "-" { line += " title=\"\(title)\"" }
    if url != "-" { line += " url=\(url)" }
    print(line)

    // 检查该元素是否支持 selectedChildren
    if depth > 0 {
        var selRef: CFTypeRef?
        let selErr = AXUIElementCopyAttributeValue(el, kAXSelectedChildrenAttribute as CFString, &selRef)
        if selErr == .success, let sel = selRef as? [AXUIElement], !sel.isEmpty {
            print("\(indent)  ⭐ selectedChildren: \(sel.count) 个")
            for s in sel {
                print("\(indent)     → title=\(strAttr(s, kAXTitleAttribute)) url=\(strAttr(s, kAXURLAttribute)) role=\(strAttr(s, kAXRoleAttribute))")
            }
        }
    }

    if let children = attr(el, kAXChildrenAttribute) as? [AXUIElement] {
        // 只深入前 30 个，避免 Dock 图标太多刷屏
        for child in children.prefix(30) {
            walk(child, depth: depth + 1, maxDepth: maxDepth, prefix: prefix)
        }
    }
}

print("=== Dock AX 树（深度 4）===")
walk(axApp, depth: 0, maxDepth: 4)
