import Foundation

/// 全局配置（简单静态存储）
enum AppConfig {
    /// 是否启用「点击 Dock 前台应用图标即最小化」
    /// nonisolated(unsafe)：仅主线程读写（设置窗口与事件回调均在主线程）
    static nonisolated(unsafe) var enabled = true
}
