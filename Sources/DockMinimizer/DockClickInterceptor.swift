import CoreGraphics
import ApplicationServices
import AppKit
import os

/// CGEventTap 事件拦截器（2026-08-11 终版：吞事件干净最小化）：
/// - 点击 Dock 中「当前前台应用」的图标且窗口可见 → **吞掉事件**（Dock 收不到），
///   逐个最小化一个窗口 —— 干净最小化，永不闪烁
/// - 其他情况（非前台任何状态 / 前台已全最小化 / 前台 0 窗口 / 未运行）→ 完全放行，
///   macOS 原生行为（按压动效 / 拉前台 / bounce 晃动 / 恢复窗口）
///
/// 血泪教训（2026-08-11 多轮实测定论，勿回退）：
/// ① 事件回调内**禁止任何 AX 调用**：跨进程 AX 枚举耗时几十~几百 ms → mouseDown 延迟
///    放行而 mouseUp 正常到达 → Dock 事件顺序颠倒 → 原生按压动效丢失。
///    解决：后台 Timer 缓存 Dock 图标 frame，回调纯内存命中。
/// ② **只要事件放行给 Dock，Dock 就会执行「显示 app 窗口」语义——无条件恢复最小化
///    窗口**（实测：延迟 0.06/0.12/0.25s 后最小化、点击后等 3s 再点，窗口必被弹回）。
///    「保留图标按压动效」与「只最小化不闪烁」不可兼得，必须二选一。
///    用户最终拍板：核心功能优先（点击前台 app = 只最小化），前台点击吞事件；
///    非前台点击完全放行（动效齐全）。
final class DockClickInterceptor: @unchecked Sendable {
    /// 命中前台应用并需要最小化时回调（逐个最小化一个窗口）
    var onFrontmostDockClick: ((NSRunningApplication) -> Void)?

    private let logger = Logger(subsystem: "local.alma.DockMinimizer", category: "interceptor")

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    // ── 激活冷却（2026-08-11 新增，修复「单击打开 Chrome/微信时界面闪一下」）──
    // 两个机制：
    // ① 系统「app 被激活」通知（didActivateApplicationNotification）→ 记录激活时刻。
    //    Dock 激活任何 app 后 activationCooldown 秒内的点击一律放行——用户意图是
    //    「打开/切换」，不是最小化（覆盖双击、连点、以及回调延迟导致的前台误判）。
    // ② tap 回调跑在专用线程（见 start()），避免主线程忙碌时回调延迟——延迟期间
    //    Dock 已激活目标 app，isFrontmost 读到新值 → 单击切换被误判为最小化。
    // 注意：接管最小化分支【不】写此记录（否则连点逐个收窗口会被冷却打断）。
    private let activationLock = NSLock()
    private var activationTimes: [String: Date] = [:] // bundleID -> 最近被 Dock 激活时刻
    // 冷却时长（2026-08-11 调优）：2.0s 误伤 toggle → 0.4s → 0.3s（用户要求更低）。
    // 天平：越低越可能漏掉双击第二下（双击切换 app 闪一下）；越高越可能误伤
    // 「切换后立即最小化」（要点两次）。0.3s 覆盖人类双击（<0.3s），不覆盖 toggle 反应（>0.3s）
    private let activationCooldown: TimeInterval = 0.3

    // ── Dock 图标 frame 缓存 ──
    // 事件回调内禁止任何 AX 调用（见类注释 ①），缓存由后台 DispatchSourceTimer 刷新
    private let cacheLock = NSLock()
    private var cachedItems: [DockItem] = []
    private let cacheTTL: TimeInterval = 0.3
    private var refreshTimer: DispatchSourceTimer?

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

        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .tailAppendEventTap,
            options: .defaultTap, // 主动 tap：命中前台 app 时吞事件（干净最小化）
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

        // 监听「app 被激活」通知：Dock 激活任何 app 后，冷却期内点击放行
        // （用户意图是打开/切换，不是最小化）
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bid = app.bundleIdentifier else { return }
            self?.activationLock.lock()
            self?.activationTimes[bid] = Date()
            self?.activationLock.unlock()
        }

        // 专用线程跑事件回调：主线程忙碌（UI 动画等）时回调可能延迟数十毫秒，
        // 期间 Dock 已处理点击并激活 app → isFrontmost 读到新值 → 单击切换被
        // 误判为「点击前台 app 最小化」→ 窗口刚出现就被收走（"打开 app 闪一下"）
        let tapThread = Thread {
            guard let source = self.runLoopSource else { return }
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CFRunLoopRun()
        }
        tapThread.name = "DockGenie.TapLoop"
        tapThread.start()

        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func handle(event: CGEvent) -> Unmanaged<CGEvent>? {
        // 功能开关关闭时完全放行
        guard AppConfig.enabled else {
            return Unmanaged.passUnretained(event)
        }

        let point = event.location

        // 1. 点击是否落在 Dock 某个图标上（缓存命中，纯内存；未运行的 app 图标也能
        //    命中但 app 为 nil，走原生行为——启动后系统会发激活通知，冷却自动生效）
        guard let item = hitTestCached(point: point),
              let app = item.app else {
            return Unmanaged.passUnretained(event)
        }

        let bid = app.bundleIdentifier ?? ""

        // 2. 激活冷却：app 刚被 Dock 激活（打开/切换意图）后短时间内不接管——
        //    否则「单击打开 Chrome」时（回调延迟/双击）会被误判为「点击前台 app
        //    最小化」→ 窗口刚出现就被收走（"闪一下"）
        activationLock.lock()
        let lastActivation = activationTimes[bid]
        activationLock.unlock()
        if let t = lastActivation, Date().timeIntervalSince(t) < activationCooldown {
            return Unmanaged.passUnretained(event)
        }

        // 3. 只接管「前台 + 有可见窗口」：吞事件 → 干净最小化。
        //    其他一切（非前台/全最小化/0 窗口）放行原生——Dock 会无条件恢复最小化
        //    窗口（见类注释 ②），非前台场景交给原生正好是用户要的行为。
        guard WindowMinimizer.isFrontmost(app),
              WindowMinimizer.hasVisibleWindows(app) else {
            return Unmanaged.passUnretained(event)
        }

        // 4. 吞掉事件，异步执行最小化（不阻塞事件回调）
        let name = app.localizedName ?? "未知"
        logger.info("接管点击: \(name, privacy: .public)（吞事件 → 最小化）")
        DispatchQueue.main.async { [weak self] in
            self?.onFrontmostDockClick?(app)
        }
        return nil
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
