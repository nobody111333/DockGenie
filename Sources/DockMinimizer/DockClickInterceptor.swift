import CoreGraphics
import ApplicationServices
import AppKit

/// CGEventTap 事件拦截器：
/// - 命中 Dock 中"当前前台应用"的图标 → 吞掉事件（Dock 收不到），触发最小化
/// - 其他情况（非前台 app、非 Dock 区域）→ 原样放行，遵循 macOS 原生行为
/// @unchecked Sendable：实例仅在主线程创建与使用，事件回调经 RunLoop 主线程执行，
/// 异步派发也回主线程，不存在跨线程共享可变状态
final class DockClickInterceptor: @unchecked Sendable {
    /// 命中并需要最小化时回调（参数为被点击的前台应用）
    var onFrontmostDockClick: ((NSRunningApplication) -> Void)?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    func start() throws {
        guard eventTap == nil else { return }

        let mask: CGEventMask = (1 << CGEventType.leftMouseDown.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .tailAppendEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, _, event, refcon in
                let interceptor = Unmanaged<DockClickInterceptor>
                    .fromOpaque(refcon!)
                    .takeUnretainedValue()
                return interceptor.handle(event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            throw NSError(
                domain: "DockMinimizer",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "无法创建事件监听（CGEventTap）"]
            )
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func handle(event: CGEvent) -> Unmanaged<CGEvent>? {
        // 功能开关关闭时完全放行
        guard AppConfig.enabled else {
            return Unmanaged.passUnretained(event)
        }

        let point = event.location

        // 1. 点击是否落在 Dock 某个图标上（未运行的 app 图标也能命中，但走原生行为）
        guard let item = DockEnumerator.hitTest(point: point),
              let app = item.app else {
            return Unmanaged.passUnretained(event)
        }

        // 2. 只有目标是"当前前台应用 且 还有可见窗口"才拦截；
        //    - 非前台 → 放行给 Dock（原生拉前台/恢复）
        //    - 前台但窗口已全部最小化 → 也放行，让 Dock 恢复窗口（否则点了永远回不来）
        guard WindowMinimizer.isFrontmost(app), WindowMinimizer.hasVisibleWindows(app) else {
            return Unmanaged.passUnretained(event)
        }

        // 3. 吞掉事件，异步执行最小化（不阻塞事件回调）
        DispatchQueue.main.async { [weak self] in
            self?.onFrontmostDockClick?(app)
        }
        return nil
    }

    deinit {
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        }
    }
}
