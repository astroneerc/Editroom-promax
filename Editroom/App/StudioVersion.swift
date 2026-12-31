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
        panel.informativeText = "基于开源 Editroom 1.3.12 的社区增强版。画面特效、花字、贴纸、滤镜、动画、转场和音频预设。特效可叠加，在右侧检查器调节顺序、时间和强度。\n\n原版和增强版独立安装。本版工程请保存为 .roomstudio，原版无法识别新增的转场。"
        panel.runModal()
    }
}
