import AppKit

/// 设置窗口：状态显示 + 功能开关 + 退出按钮
/// 关闭窗口即退出 app（避免"找不到退出入口"）
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let toggle = NSButton(
        checkboxWithTitle: "启用：点击 Dock 前台应用图标即最小化",
        target: nil, action: nil
    )

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 250),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        self.init(window: window)
        window.title = "DockGenie"
        window.delegate = self
        window.isReleasedWhenClosed = false

        let content = NSView(frame: window.contentView!.bounds)

        // 标题 / 状态
        let title = NSTextField(labelWithString: "DockGenie")
        title.font = .systemFont(ofSize: 18, weight: .bold)
        title.frame = NSRect(x: 20, y: 208, width: 340, height: 26)

        let status = NSTextField(labelWithString: "🟢 运行中")
        status.font = .systemFont(ofSize: 13, weight: .medium)
        status.textColor = .systemGreen
        status.frame = NSRect(x: 20, y: 180, width: 340, height: 20)

        // 说明
        let desc = NSTextField(wrappingLabelWithString:
            "点击 Dock 中「前台应用」的图标，即可用 macOS 原生动画将其最小化；\n"
            + "点击其他应用图标则保持系统默认行为。")
        desc.font = .systemFont(ofSize: 12)
        desc.textColor = .secondaryLabelColor
        desc.frame = NSRect(x: 20, y: 128, width: 340, height: 44)

        // 功能开关
        toggle.state = AppConfig.enabled ? .on : .off
        toggle.frame = NSRect(x: 18, y: 96, width: 344, height: 20)
        toggle.target = self
        toggle.action = #selector(toggleChanged(_:))

        // 退出按钮
        let quit = NSButton(title: "退出 DockGenie", target: NSApp, action: #selector(NSApplication.terminate(_:)))
        quit.bezelStyle = .rounded
        quit.frame = NSRect(x: 20, y: 28, width: 160, height: 34)

        content.addSubview(title)
        content.addSubview(status)
        content.addSubview(desc)
        content.addSubview(toggle)
        content.addSubview(quit)

        window.contentView = content
        window.center()
    }

    func show() {
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func toggleChanged(_ sender: NSButton) {
        AppConfig.enabled = (sender.state == .on)
    }

    func windowWillClose(_ notification: Notification) {
        // 关闭窗口即退出（菜单栏图标不可用时保证有明确的退出入口）
        NSApp.terminate(nil)
    }
}
