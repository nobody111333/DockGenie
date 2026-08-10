import ApplicationServices
import AppKit

/// Dock 上的一个图标项（应用、文件夹、分隔线等）
struct DockItem {
    let url: URL?
    let frame: CGRect

    var bundleID: String? {
        url.flatMap { Bundle(url: $0)?.bundleIdentifier }
    }

    var app: NSRunningApplication? {
        guard let bundleID else { return nil }
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
    }
}

/// 枚举 Dock 图标：读取 Dock 进程的 AX 树，找 AXList 下的所有 AXDockItem
enum DockEnumerator {
    static func dockPID() -> pid_t? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier
    }

    /// 枚举 Dock 中所有图标项（已实测：每个 AXDockItem 都有 AXFrame + AXURL）
    static func enumerateItems() -> [DockItem] {
        guard let pid = dockPID() else { return [] }
        let app = AXUIElementCreateApplication(pid)
        guard let children = app.attribute(kAXChildrenAttribute) as? [AXUIElement] else { return [] }

        // children[0] 即 AXList（Dock 图标容器），实测结构如此
        guard let list = children.first else { return [] }
        let items: [DockItem] = list.children().compactMap { DockItem(element: $0) }
        return items
    }

    /// 命中判断：点击坐标落在哪个图标内（带小容差，防手抖）
    static func hitTest(point: CGPoint, tolerance: CGFloat = 3) -> DockItem? {
        let target = CGRect(origin: point, size: .zero).insetBy(dx: -tolerance, dy: -tolerance)
        for item in enumerateItems() {
            if item.frame.intersects(target) || item.frame.contains(point) {
                return item
            }
        }
        return nil
    }
}

extension DockItem {
    init?(element: AXUIElement) {
        frame = element.frame()
        url = element.attribute(kAXURLAttribute) as? URL
        // 非应用图标（文件夹/废纸篓等）没有 URL，直接排除
        guard url != nil else { return nil }
    }
}

extension AXUIElement {
    /// kAX* 常量在 Swift 中均为 String，统一在此转 CFString
    func attribute(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, name as CFString, &value) == .success else { return nil }
        return value
    }

    func children() -> [AXUIElement] {
        attribute(kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    /// AXFrame = kAXPosition(CGPoint) + kAXSize(CGSize)，需用 AXValue 解析
    func frame() -> CGRect {
        var origin = CGPoint.zero
        var size = CGSize.zero

        if let posValue = attribute(kAXPositionAttribute),
           CFGetTypeID(posValue) == AXValueGetTypeID() {
            AXValueGetValue(posValue as! AXValue, .cgPoint, &origin)
        }
        if let sizeValue = attribute(kAXSizeAttribute),
           CFGetTypeID(sizeValue) == AXValueGetTypeID() {
            AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
        }
        return CGRect(origin: origin, size: size)
    }
}
