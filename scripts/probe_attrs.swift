// 探测 AXDockItem 的属性清单和 AXList 的 selectedChildren
import Cocoa
import ApplicationServices

let dockPID = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier ?? 0
let axApp = AXUIElementCreateApplication(dockPID)

func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
    var ref: CFTypeRef?
    return AXUIElementCopyAttributeValue(el, name as CFString, &ref) == .success ? ref : nil
}
func strAttr(_ el: AXUIElement, _ name: String) -> String {
    return (attr(el, name) as? String) ?? "-"
}
func attrNames(_ el: AXUIElement) -> [String] {
    var names: CFArray?
    guard AXUIElementCopyAttributeNames(el, &names) == .success, let n = names as? [String] else { return [] }
    return n
}

// 找到 AXList
guard let children = attr(axApp, kAXChildrenAttribute) as? [AXUIElement],
      let list = children.first else {
    print("找不到 AXList"); exit(1)
}
print("=== AXList 支持的所有属性 ===")
print(attrNames(list).sorted().joined(separator: ", "))

// AXList 上的 selectedChildren（悬停状态）
print("\n=== AXList.selectedChildren ===")
if let sel = attr(list, kAXSelectedChildrenAttribute) as? [AXUIElement] {
    print("数量: \(sel.count)")
    for s in sel {
        print("  → title=\(strAttr(s, kAXTitleAttribute)) url=\(strAttr(s, kAXURLAttribute)) desc=\(strAttr(s, kAXDescriptionAttribute))")
    }
} else {
    print("nil（无悬停）")
}

// 第一个 AXDockItem 的属性清单
if let items = attr(list, kAXChildrenAttribute) as? [AXUIElement], let first = items.first {
    print("\n=== 第一个 AXDockItem (\(strAttr(first, kAXTitleAttribute))) 的属性 ===")
    let names = attrNames(first).sorted()
    print(names.joined(separator: ", "))
    print("\n--- 关键属性值 ---")
    print("role: \(strAttr(first, kAXRoleAttribute))")
    print("title: \(strAttr(first, kAXTitleAttribute))")
    print("url: \(strAttr(first, kAXURLAttribute))")
    print("desc: \(strAttr(first, kAXDescriptionAttribute))")
    print("selected: \((attr(first, kAXSelectedAttribute) as? Bool).map(String.init) ?? "-")")
    print("focused: \((attr(first, kAXFocusedAttribute) as? Bool).map(String.init) ?? "-")")
}
