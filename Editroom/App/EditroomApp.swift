import SwiftUI

/// Receives files dropped on the Dock icon or opened with the app from Finder. They can arrive
/// before the editor exists, so they wait until it does.
final class AppDelegate: NSObject, NSApplicationDelegate {
    static weak var shared: AppDelegate?
    private var pending: [URL] = []
    /// Files dropped on the icon or opened from Finder while Editroom was quit: it starts on a new
    /// project with them, instead of reopening the last one.
    private(set) var openedAtLaunch = false
    private(set) var launching = true

    @MainActor weak var model: EditorModel? {
        didSet {
            flush()
            if let model { MCPServer.shared.attach(model) }
        }
    }

    override init() {
        super.init()
        AppDelegate.shared = self
    }

    /// The very first time Editroom opens, its window fills the screen (less the menu bar and Dock).
    /// After that macOS remembers whatever size the person leaves it at.
    private func fillScreenOnFirstLaunch() {
        let key = "filledScreenOnFirstLaunch"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        var token: NSObjectProtocol?
        let fill: (NSWindow) -> Void = { window in
            guard !UserDefaults.standard.bool(forKey: key),
                  window.identifier?.rawValue.hasPrefix("main") == true,
                  let screen = window.screen ?? NSScreen.main else { return }
            window.setFrame(screen.visibleFrame, display: true, animate: false)
            UserDefaults.standard.set(true, forKey: key)
            if let token { NotificationCenter.default.removeObserver(token) }
        }
        token = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeMainNotification, object: nil, queue: .main) { note in
            MainActor.assumeIsolated { if let w = note.object as? NSWindow { fill(w) } }
        }
        DispatchQueue.main.async { NSApp.windows.forEach(fill) }
    }

    @objc private func openDocuments(_ event: NSAppleEventDescriptor, withReply reply: NSAppleEventDescriptor) {
        guard let list = event.paramDescriptor(forKeyword: keyDirectObject) else { return }
        var urls: [URL] = []
        let count = list.numberOfItems
        // A single file can come as the item itself rather than a list of one.
        for i in 0..<max(count, 1) {
            let item = count > 0 ? list.atIndex(i + 1) : list
            if let url = item?.fileURLValue { urls.append(url) }
        }
        guard !urls.isEmpty else { return }
        application(NSApp, open: urls)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Files dropped on the Dock icon or opened from Finder once Editroom is running come here directly. Left to
        // SwiftUI, each one presented the window again, fading it out and back in. (Set after SwiftUI's own handler,
        // which replaces one set any earlier; files that open the app still arrive through it, as the window opens.)
        DispatchQueue.main.async {
            NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(self.openDocuments(_:withReply:)),
                                                         forEventClass: AEEventClass(kCoreEventClass), andEventID: AEEventID(kAEOpenDocuments))
        }
        // Files that open the app arrive just before this; any after it are dropped on a running Editroom.
        DispatchQueue.main.async { self.launching = false }
        fillScreenOnFirstLaunch()
        // macOS adds Services to the app menu, and Writing Tools, AutoFill, Start Dictation and Emoji &
        // Symbols to the Edit menu. None of them help with editing video, so they come out once the menus
        // exist, and again whenever they're put back (SwiftUI rebuilds menus as commands change).
        DispatchQueue.main.async { MenuCleanup.removeExtras() }
        if CommandLine.arguments.contains("--dump-menu") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                for top in NSApp.mainMenu?.items ?? [] {
                    NSLog("MENU %@", top.title)
                    for i in top.submenu?.items ?? [] {
                        NSLog("MENU    %@ [%@ %lu] %@%@", i.title, i.keyEquivalent, i.keyEquivalentModifierMask.rawValue, i.action.map { NSStringFromSelector($0) } ?? "-", i.isEnabled ? "" : " (off)")
                    }
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Updates.shared.start() }
        NotificationCenter.default.addObserver(forName: NSMenu.didAddItemNotification, object: nil, queue: .main) { note in
            // Tidied once SwiftUI has finished updating the menus, never in the middle of it.
            MainActor.assumeIsolated { MenuCleanup.scheduleTidy() }
        }
    }

    /// With Auto-save off, unsaved changes ask Save, Don't Save or Cancel before Editroom quits.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated { Workspace.shared.confirmQuit() } ? .terminateNow : .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { Workspace.shared.autosaveAll() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated {
            if launching { openedAtLaunch = true }
            pending += urls
            flush()
        }
    }

    @MainActor private func flush() {
        guard model != nil, !pending.isEmpty else { return }
        let urls = pending
        pending = []
        Workspace.shared.openFromOutside(urls, atLaunch: openedAtLaunch && !flushedOnce)
        flushedOnce = true
    }
    private var flushedOnce = false
}

/// Takes macOS's extra menu items back out, found by what they do rather than their titles so it holds in
/// any language, then tidies the separators they leave behind.
@MainActor
enum MenuCleanup {
    private static var tidyPending = false

    /// One tidy of the whole menu bar after the current round of menu changes.
    static func scheduleTidy() {
        guard !tidyPending else { return }
        tidyPending = true
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                tidyPending = false
                removeExtras()
            }
        }
    }

    static func removeExtras() {
        for top in NSApp.mainMenu?.items ?? [] {
            if let menu = top.submenu { removeExtras(in: menu) }
        }
    }

    static func removeExtras(in menu: NSMenu) {
        menu.items.filter(isExtra).forEach(menu.removeItem)
        // macOS adds Enter Full Screen to the end of View; it gets a line of its own above it.
        if let i = menu.items.firstIndex(where: { $0.action == #selector(NSWindow.toggleFullScreen(_:)) }),
           i > 0, !menu.items[i - 1].isSeparatorItem {
            menu.insertItem(.separator(), at: i)
        }
        // No separator at either end of a menu, or two in a row.
        while menu.items.last?.isSeparatorItem == true { menu.removeItem(at: menu.items.count - 1) }
        while menu.items.first?.isSeparatorItem == true { menu.removeItem(at: 0) }
        for i in stride(from: menu.items.count - 1, to: 0, by: -1) where menu.items[i].isSeparatorItem && menu.items[i - 1].isSeparatorItem {
            menu.removeItem(at: i)
        }
    }

    private static func isExtra(_ item: NSMenuItem) -> Bool {
        // Close and ⌘W are gone: there's one editor window, and ⌘Q quits.
        let actions: Set<String> = ["startDictation:", "orderFrontCharacterPalette:", "performClose:", "closeAll:"]
        let identifiers: Set<String> = ["__NSTextViewContextSubmenuIdentifierWritingTools", "_NSMenuItemAutoFillIdentifier",
                                        "_NSMenuItemLegacyWritingToolsSeparatorIdentifier"]
        if let services = NSApp.servicesMenu, item.submenu === services { return true }
        return item.identifier.map { identifiers.contains($0.rawValue) } == true
            || item.action.map { actions.contains(NSStringFromSelector($0)) } == true
    }
}

/// Editroom › About Editroom: the standard panel, with one quiet line of credits under the version.
enum AboutPanel {
    @MainActor static func show() {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let base: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: style,
        ]
        let credits = NSMutableAttributedString()
        func add(_ text: String, link: String? = nil) {
            var attributes = base
            if let link { attributes[.link] = URL(string: link) }
            credits.append(NSAttributedString(string: text, attributes: attributes))
        }
        add("Based on ")
        add("Editroom", link: "https://github.com/robbietilton/Editroom")
        add(" · Optional ")
        add("FFmpeg", link: "https://ffmpeg.org")
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApp.activate()
        // Links in the text's own colour (white in Dark, black in Light), underlined, not the system blue.
        func textViews(_ view: NSView) -> [NSTextView] { view.subviews.flatMap { ($0 as? NSTextView).map { [$0] } ?? textViews($0) } }
        for window in NSApp.windows {
            for text in textViews(window.contentView ?? NSView()) where text.string == credits.string {
                text.linkTextAttributes = [.foregroundColor: NSColor.labelColor, .underlineStyle: NSUnderlineStyle.single.rawValue,
                                           .cursor: NSCursor.pointingHand]
            }
        }
    }
}

@main
struct EditroomApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var workspace = Workspace.shared
    /// The project in the tab in front: the menus act on it.
    private var model: EditorModel { workspace.active }
    @StateObject private var keys = ShortcutStore.shared

    init() {
        // `--mcp`: a go-between for an AI agent, with no window. Never returns.
        MCPBridge.runIfRequested()

        if let n = CommandLine.arguments.firstIndex(of: "--studio-test"), CommandLine.arguments.count > n+1 {
            StudioChecks.run(CommandLine.arguments[n+1])
        }
        FormatCheck.runIfRequested()
    }

    /// The app used to be called Cut and Play. Its settings and its Application Support folder
    /// (recovery file, converted and reversed media) move over once, the first time Editroom runs.
    private static func carryOverFromCutAndPlay() {
        let defaults = UserDefaults.standard
        if let id = Bundle.main.bundleIdentifier,
           defaults.persistentDomain(forName: id)?.isEmpty ?? true,
           let old = defaults.persistentDomain(forName: "com.wonderassembly.CutAndPlay"), !old.isEmpty {
            defaults.setPersistentDomain(old, forName: id)
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let old = support.appendingPathComponent("CutAndPlay", isDirectory: true)
        let new = support.appendingPathComponent("Editroom", isDirectory: true)
        if FileManager.default.fileExists(atPath: old.path), !FileManager.default.fileExists(atPath: new.path) {
            try? FileManager.default.moveItem(at: old, to: new)
            let recovery = new.appendingPathComponent("Recovery")
            try? FileManager.default.moveItem(at: recovery.appendingPathComponent("Untitled.cutplay"),
                                              to: recovery.appendingPathComponent("Untitled.room"))
        }
    }

    var body: some Scene {
        Window("Editroom Studio", id: "main") {
            WindowRoot(workspace: workspace)
                .frame(minWidth: 1080, minHeight: 680)
        }
        .defaultSize(width: 1480, height: 940)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("关于 Editroom Studio") { AboutPanel.show() }
                Button("原版与增强版说明") { Updates.shared.check() }
            }
            CommandGroup(replacing: .newItem) {
                Button("工程库") { workspace.showLibrary() }
                    .keyboardShortcut("0", modifiers: [.command, .shift])
                    .disabled(workspace.inLibrary)
                Button("新建工程…") { model.newProject() }.keyboardShortcut(keys.menu(.new))
                Button("打开工程…") { model.openProject() }.keyboardShortcut(keys.menu(.open))
                Menu("最近打开") {
                    ForEach(model.recentProjects, id: \.self) { url in
                        Button(url.deletingPathExtension().lastPathComponent) { model.openRecent(url) }
                    }
                    if !model.recentProjects.isEmpty { Divider() }
                    Button("清空最近记录") { model.clearRecents() }
                        .disabled(model.recentProjects.isEmpty)
                }
                Divider()
                Button("保存工程") { model.save() }.keyboardShortcut(keys.menu(.save)).disabled(workspace.inLibrary)
                Button("工程另存为…") { model.saveAs() }.keyboardShortcut(keys.menu(.saveAs)).disabled(workspace.inLibrary)
                Divider()
                Button("导入素材…") { model.showImportPanel() }.keyboardShortcut(keys.menu(.importMedia)).disabled(workspace.inLibrary)
                Button("导出视频…") { model.showExport = true }.keyboardShortcut(keys.menu(.export)).disabled(workspace.inLibrary)
                Divider()
                // Always on: with Settings in front it closes Settings.
                Button("关闭") { workspace.closeActive() }.keyboardShortcut(keys.menu(.closeTab))
            }
            CommandGroup(replacing: .undoRedo) {
                if !workspace.inLibrary {
                Button("撤销") { model.undo() }.keyboardShortcut(keys.menu(.undo))
                Button("重做") { model.redo() }.keyboardShortcut(keys.menu(.redo))
                }
            }
            CommandMenu("片段") {
                if !workspace.inLibrary {
                Button(model.studioHiddenSelection ? "启用片段" : "停用片段") { model.studioToggleHidden() }
                    .keyboardShortcut(keys.menu(.studioVisibility)).disabled(!model.studioCanHide)
                Button(model.studioMutedSelection ? "取消静音" : "静音") { model.studioToggleMute() }
                    .keyboardShortcut(keys.menu(.studioAudio)).disabled(!model.studioCanMute)
                Button(model.studioGroupedSelection ? "解除编组" : "编组") { model.studioToggleGroup() }
                    .keyboardShortcut(keys.menu(.studioGrouping)).disabled(!model.studioCanGroup)
                Divider()
                Menu("画面变换") {
                    Button("水平镜像") { model.studioGeometry(.flipX) }
                    Button("垂直镜像") { model.studioGeometry(.flipY) }
                    Button("顺时针旋转 90°") { model.studioGeometry(.rotate) }
                    Button("重置旋转和镜像") { model.studioGeometry(.reset) }
                    Divider()
                    Button("等比填满画布") { model.studioGeometry(.fill) }
                    Button("完整适应画布") { model.studioGeometry(.fit) }
                }.disabled(!model.studioCanTransform)
                Button("导入 SRT 字幕…") { model.studioImportSubtitles() }
                Button("导出 SRT 字幕…") { model.studioExportSubtitles() }
                Divider()
                Menu("创作素材") {
                    ForEach(StudioBin.allCases.filter { $0 != .loop },id:\.self) { bin in
                        Button(bin.rawValue) { NotificationCenter.default.post(name:.init("StudioShowPresets"),object:bin) }
                    }
                }
                Button("片段动画") { NotificationCenter.default.post(name: .init("StudioShowAnimations"), object: nil) }
                Button("转场库") { NotificationCenter.default.post(name: .init("StudioShowTransitions"), object: nil) }
                Button("替换素材…") { model.studioReplaceSelected() }.disabled(!model.canStudioReplaceSelected)
                Divider()
                Toggle("自动收拢 · 删除主轨片段时合拢空隙", isOn: bind(\.studioMagnet))
                Toggle("全轨联动 · 收拢时同步裁切其他未锁定轨道", isOn: bind(\.studioLink))
                Button("合拢播放头所在的主轨空隙") { model.studioCloseGap() }
                Button("合拢主轨全部片段间隙") { model.studioClose(StudioCuts(model.project.studioGaps())) }
                Divider()
                Button("在播放头处分割") { model.splitAtPlayhead() }.keyboardShortcut(keys.menu(.split))
                Button("在接缝添加叠化") { model.addTransitionAtPlayhead() }.keyboardShortcut(keys.menu(.addDissolve))
                    .disabled(!model.canAddDissolve)
                Button("均衡音量") { model.evenOutLevels() }
                Button("分离音频") { model.detachAudio() }.keyboardShortcut(keys.menu(.detachAudio))
                    .disabled(!model.selectionIsLinked)
                Button("插入副本") { model.duplicateSelection() }.keyboardShortcut(keys.menu(.duplicate))
                    .disabled(!model.canDuplicate)
                Button("定格") { model.freezeFrame() }.keyboardShortcut(keys.menu(.freezeFrame))
                    .disabled(!model.canFreezeFrame)
                Group {
                    Button("倒放") { model.reverseSelection() }.keyboardShortcut(keys.menu(.reverse))
                        .disabled(!model.canReverse)
                    Button("整组倒放") { model.reverseSelection(asGroup: true) }
                        .disabled(!model.canReverseAsGroup)
                }
                Divider()
                Button("复制属性") { model.copyProperties() }
                    .keyboardShortcut(keys.menu(.copyProperties))
                    .disabled(!model.canCopyProperties)
                Button("粘贴属性") { model.pasteProperties() }
                    .keyboardShortcut(keys.menu(.pasteProperties))
                    .disabled(!model.canPasteProperties)
                Button("复制调色") { model.copyGrade() }
                    .keyboardShortcut(keys.menu(.copyGrade))
                    .disabled(!model.canCopyGrade)
                Button("粘贴调色") { model.pasteGrade() }
                    .keyboardShortcut(keys.menu(.pasteGrade))
                    .disabled(!model.canPasteGrade)
                Divider()
                Button("按片段匹配序列") { if let a = model.matchableAsset { model.matchSequence(to: a) } }
                    .disabled(model.matchableAsset.map { model.sequenceMatches($0) } ?? true)
                Button("在素材库中显示") { model.revealInMedia() }.keyboardShortcut(keys.menu(.revealInMedia))
                    .disabled(model.revealableAsset == nil)
                Divider()
                Button("删除") { model.deleteSelected() }.keyboardShortcut(keys.menu(.delete))
                    .disabled(!model.canDeleteSelected)
                Button("波纹删除") { model.deleteSelected(ripple: true) }.keyboardShortcut(keys.menu(.rippleDelete))
                    .disabled(!model.canDeleteSelected)
                Button("波纹修剪起点至播放头") { model.rippleTrim(head: true) }.keyboardShortcut(keys.menu(.rippleTrimStart))
                    .disabled(!model.canRippleTrim)
                Button("波纹修剪终点至播放头") { model.rippleTrim(head: false) }.keyboardShortcut(keys.menu(.rippleTrimEnd))
                    .disabled(!model.canRippleTrim)
                Button("合拢所有间隙") { model.closeAllGaps() }
                Divider()
                Button("Add Text") { model.addAtPlayhead(.text) }.keyboardShortcut(keys.menu(.addText))
                Button("Add Solid") { model.addAtPlayhead(.solid) }
                Button(model.captionsMenuTitle) { model.captionsFromMenu() }
                    .disabled(!model.canCaption)
                Divider()
                Button("Add Video Track") { model.addTrack(.video) }
                Button("Add Audio Track") { model.addTrack(.audio) }
                }
            }
            // Plain-key shortcuts (M, I, O, ⇧X) are run by the editor window first (KeyCommands), and
            // typed as text in a text field.
            CommandMenu("标记") {
                if !workspace.inLibrary {
                Button("Add Marker") { model.addMarker() }.keyboardShortcut(keys.menu(.addMarker))
                Button("Clear All Markers") { model.clearMarkers() }
                    .disabled((model.project.markers ?? []).isEmpty)
                Divider()
                Button("Set In") { model.setInPoint() }.keyboardShortcut(keys.menu(.setIn))
                Button("Set Out") { model.setOutPoint() }.keyboardShortcut(keys.menu(.setOut))
                Button("Clear In and Out") { model.clearRange() }.keyboardShortcut(keys.menu(.clearInOut))
                    .disabled(model.project.inPoint == nil && model.project.outPoint == nil)
            }
            }
            CommandGroup(after: .toolbar) {
                if !workspace.inLibrary {
                Button("Zoom In") { model.zoom(by: 1.4) }.keyboardShortcut(keys.menu(.zoomIn))
                Button("Zoom Out") { model.zoom(by: 1 / 1.4) }.keyboardShortcut(keys.menu(.zoomOut))
                Button("Zoom to Fit") { model.zoomToFit() }.keyboardShortcut(keys.menu(.zoomToFit))
                Divider()
                // The timeline toolbar's toggles, in the same order, ticked when on. Typing in a text
                // field keeps these single keys (see KeyCommands); macOS puts Enter Full Screen after
                // them, and MenuCleanup keeps a line above it.
                Toggle("Filmstrips", isOn: bind(\.thumbnails))
                Toggle("Snapping", isOn: bind(\.snapping)).keyboardShortcut(keys.menu(.snapping))
                Toggle("Sticky Edges", isOn: bind(\.sticky)).keyboardShortcut(keys.menu(.sticky))
                Toggle("Skimming", isOn: bind(\.skimming)).keyboardShortcut(keys.menu(.skimming))
                Toggle("Audio Scrubbing", isOn: bind(\.audioScrub)).keyboardShortcut(keys.menu(.audioScrubbing))
            }
            }
            CommandGroup(before: .windowArrangement) {
                if !workspace.inLibrary {
                Button("Show Previous Tab") { workspace.selectPrevious() }.keyboardShortcut(keys.menu(.previousTab))
                    .disabled(workspace.tabs.count < 2)
                Button("Show Next Tab") { workspace.selectNext() }.keyboardShortcut(keys.menu(.nextTab))
                    .disabled(workspace.tabs.count < 2)
                Divider()
            }
            }
        }
        Settings {
            SettingsView(model: model)
        }
    }

    private func bind(_ key: ReferenceWritableKeyPath<EditorModel, Bool>) -> Binding<Bool> {
        let model = model
        return Binding(get: { model[keyPath: key] }, set: { model[keyPath: key] = $0 })
    }
}
