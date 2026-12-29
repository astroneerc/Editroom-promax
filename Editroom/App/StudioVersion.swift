import AppKit
import Combine
@MainActor final class Updates: ObservableObject {
    static let shared = Updates()
    let running = false
    let canCheck = false
    var lastCheck: Date? { nil }
    var automatic = false
    func start() {}
    func check() {
        let panel = NSAlert()
        panel.messageText = "Editroom Studio"
        panel.informativeText = "基于开源 Editroom 1.3.12 的社区增强版。接缝转场、片段动画、片段停用与静音、恢复原始音频、编组、全轨联动和替换素材。\n\n原版和增强版独立安装。本版工程请保存为 .roomstudio，原版无法识别新增的转场。"
        panel.runModal()
    }
}
