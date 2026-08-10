import CoreGraphics
import ApplicationServices
import AppKit
import os

/// CGEventTap 事件拦截器（2026-08-11 定稿 v3：放行事件保动效 + 延迟最小化防闪烁）：
/// - 点击 Dock 中「当前前台应用」的图标 → 事件放行（Dock 正常播放按压动效），
///   在 mouseUp 后**延迟**执行最小化——等 Dock 完成「激活」语义再收窗口，
///   避免「先最小化再最大化」闪烁（详见下方机制说明）
/// - 其他情况（非前台、未运行、0 窗口）→ 完全放行，macOS 原生行为
///
/// 机制说明（2026-08-11 实测推理，勿回退）：
/// ① 事件回调内**禁止任何 AX 调用**：跨进程 AX 枚举（enumerateItems）耗时几十~几百 ms，
///    延迟 mouseDown 放行而 mouseUp 正常到达 → Dock 事件顺序颠倒 → 原生按压动效
///    （图标缩小变黑回弹）丢失。解决：后台 Timer 每 0.3s 刷新 Dock 图标 frame 缓存，
///    回调只做纯内存几何命中（微秒级）。
/// ② Dock 的点击语义 = 「激活 app」：若点击时 app 已无可见窗口（如刚被最小化），
///    系统会在激活时自动恢复其窗口。因此 mouseUp 后立即最小化会被 Dock 的激活抵消
///    → 窗口先收走又弹回（闪烁）。解决：mouseUp 后延迟 actionDelay（0.25s），
///    等 Dock 激活完成（前台 app 激活无视觉副作用）再最小化 → 动效完整、窗口只收一次。
/// ③ 只接管「down 时处于前台」的 app：点击非前台 app 后它会被 Dock 激活变前台，
///    若用 up/延迟时的前台状态判断会误伤（把用户切换操作变成最小化）。
final class DockClickInterceptor: @unchecked Sendable {
    /// 延迟后需要最小化时回调（参数为点击时处于前台的应用，逐个最小化一个窗口）
    var onFrontmostDockClick: ((NSRunningApplication) -> Void)?

    private let logger = Logger(subsystem: "local.alma.DockMinimizer", category: "interceptor")

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    // ── Dock 图标 frame 缓存 ──
    // 事件回调内禁止任何 AX 调用（见类注释 ①），缓存由后台 DispatchSourceTimer 刷新
    private let cacheLock = NSLock()
    private var cachedItems: [DockItem] = []
    private let cacheTTL: TimeInterval = 0.3
    private var refreshTimer: DispatchSourceTimer?

    // ── 点击状态机 ──
    // mouseDown 只记录（app + 是否前台），永远放行事件；mouseUp 后延迟执行最小化。
    // down 时非前台 → 不接管（原生切换）；延迟期间若 app 已失前台 → 跳过（用户切走了）
    private var pendingApp: NSRunningApplication?
    private var pendingWasFrontmost = false
    /// 等 Dock 完成「激活」语义的延迟（实测调优点：0.25s 无闪烁但手感慢 →
    /// 0.12s 接近原生 → 2026-08-11 再压至 0.06s 用户要求更低；若闪烁回归再回调）
    private let actionDelay: TimeInterval = 0.06

    func start() throws {
        guard eventTap == nil else { return }

        // 立即刷新一次缓存，并启动后台周期刷新（不阻塞事件回调线程）
        refreshCache()
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .userInteractive))
        timer.schedule(deadline: .now() + cacheTTL, repeating: cacheTTL)
        timer.setEventHandler { [weak self] in
            self?.refreshCache()
        }
        timer.resume()
        refreshTimer = timer

        let mask: CGEventMask = (1 << CGEventType.leftMouseDown.rawValue)
            | (1 << CGEventType.leftMouseUp.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .tailAppendEventTap,
            // listenOnly：只观察不干预，系统保证事件原样到达 Dock，原生按压动效 100% 保留
            options: .listenOnly,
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

    /// 所有事件一律放行（listenOnly tap 也吞不掉事件），只做状态记录
    private func handle(event: CGEvent) -> Unmanaged<CGEvent>? {
        if event.type == .leftMouseDown {
            handleDown(event)
        } else if event.type == .leftMouseUp {
            handleUp(event)
        }
        return Unmanaged.passUnretained(event)
    }

    /// mouseDown：纯内存操作（缓存命中 + 本地前台查询），记录状态，绝不阻塞事件流
    private func handleDown(_ event: CGEvent) {
        guard AppConfig.enabled else {
            pendingApp = nil
            return
        }
        let point = event.location
        guard let item = hitTestCached(point: point),
              let app = item.app else {
            pendingApp = nil
            return
        }
        pendingApp = app
        pendingWasFrontmost = WindowMinimizer.isFrontmost(app)
        let name = app.localizedName ?? "未知"
        let wasFrontmost = pendingWasFrontmost
        logger.info("点击 Dock 图标: \(name, privacy: .public) 前台=\(wasFrontmost)")
    }

    /// mouseUp：事件已放行、Dock 动效已播完；延迟到 Dock 激活完成后再最小化（防闪烁）
    private func handleUp(_ event: CGEvent) {
        guard let app = pendingApp else { return }
        let wasFrontmost = pendingWasFrontmost
        pendingApp = nil
        // down 时非前台 → 原生切换，不接管（否则每次切 app 都会被误最小化）
        guard wasFrontmost else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + actionDelay) { [weak self] in
            guard let self,
                  // 用户没在延迟期间切走（点击语义完成后 app 应保持前台）
                  WindowMinimizer.isFrontmost(app),
                  // 窗口仍可见才最小化（已被用户手动收走则不重复动作）
                  WindowMinimizer.hasVisibleWindows(app)
            else {
                self?.logger.info("跳过最小化: \(app.localizedName ?? "未知", privacy: .public)（延迟期间状态变化）")
                return
            }
            self.logger.info("执行最小化: \(app.localizedName ?? "未知", privacy: .public)")
            self.onFrontmostDockClick?(app)
        }
    }

    /// 后台刷新 Dock 图标缓存（AX 枚举，仅允许在此/启动时执行，绝不在事件回调里执行）
    private func refreshCache() {
        let items = DockEnumerator.enumerateItems()
        cacheLock.lock()
        cachedItems = items
        cacheLock.unlock()
    }

    /// 用缓存做纯内存几何命中（微秒级，可在事件回调中安全调用）
    private func hitTestCached(point: CGPoint, tolerance: CGFloat = 3) -> DockItem? {
        let target = CGRect(origin: point, size: .zero).insetBy(dx: -tolerance, dy: -tolerance)
        cacheLock.lock()
        let items = cachedItems
        cacheLock.unlock()
        for item in items {
            if item.frame.intersects(target) || item.frame.contains(point) {
                return item
            }
        }
        return nil
    }

    deinit {
        refreshTimer?.cancel()
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        }
    }
}
