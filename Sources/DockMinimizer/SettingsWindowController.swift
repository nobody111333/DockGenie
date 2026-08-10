import AppKit
import ServiceManagement

/// 设置窗口：启动即显示，包含运行状态、开机自启开关、退出按钮
/// 关闭窗口即退出 app（保证随时可退出）
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow!
    private let launchSwitch = NSButton(checkboxWithTitle: "登录时自动启动 DockGenie", target: nil, action: nil)

    func show() {
        buildWindow()
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - UI

    private func buildWindow() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 230),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "DockGenie"
        window.delegate = self
        window.isReleasedWhenClosed = false

        // 图标
        let iconView = NSImageView(frame: NSRect(x: 24, y: 150, width: 64, height: 64))
        iconView.image = NSImage(named: NSImage.applicationIconName)

        // 标题
        let titleLabel = NSTextField(labelWithString: "DockGenie")
        titleLabel.font = .systemFont(ofSize: 20, weight: .bold)
        titleLabel.frame = NSRect(x: 104, y: 178, width: 240, height: 28)

        // 状态行
        let statusLabel = NSTextField(wrappingLabelWithString: "🟢 运行中\n点击 Dock 中前台应用图标即可最小化")
        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.frame = NSRect(x: 104, y: 140, width: 250, height: 40)

        // 开机自启开关
        launchSwitch.target = self
        launchSwitch.action = #selector(launchSwitchChanged)
        launchSwitch.frame = NSRect(x: 28, y: 84, width: 320, height: 24)
        updateLaunchState()

        // 退出按钮
        let quitButton = NSButton(title: "退出 DockGenie", target: self, action: #selector(quitClicked))
        quitButton.bezelStyle = .rounded
        quitButton.keyEquivalent = "\r"
        quitButton.frame = NSRect(x: 28, y: 24, width: 324, height: 32)

        for v in [iconView, titleLabel, statusLabel, launchSwitch, quitButton] {
            window.contentView?.addSubview(v)
        }
    }

    // MARK: - 开机自启

    private func updateLaunchState() {
        launchSwitch.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func launchSwitchChanged() {
        do {
            if launchSwitch.state == .on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // 注册失败 → 还原开关并提示
            updateLaunchState()
            let alert = NSAlert()
            alert.messageText = "开机自启设置失败"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.addButton(withTitle: "好")
            alert.runModal()
        }
    }

    // MARK: - 退出

    @objc private func quitClicked() {
        NSApp.terminate(nil)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        // 关闭窗口 = 隐藏到菜单栏（app 常驻，保证菜单栏图标持续存在）
        // 退出走菜单栏菜单「退出 DockGenie」
        window.orderOut(nil)
        return false
    }

    /// 菜单栏菜单「显示设置窗口」入口
    @objc func showFromMenu() {
        show()
    }
}
