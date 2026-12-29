import AppKit
import UniformTypeIdentifiers

/// A replace edit targets a single timeline instance, never the source library entry.
/// Keep its ID (selection, linked audio and transitions depend on it), track, and timing.
struct StudioReplacement {
    struct Problem: LocalizedError {
        let reason: String
        var errorDescription: String? { reason }
        init(_ reason: String) { self.reason = reason }
    }

    let clip: Clip
    let requiresSpeedChange: Bool
    let handleDuration: Double

    static func unavailable(_ old: Clip, in project: Project) -> String? {
        guard project.track(old.trackID) != nil, !project.isLocked(old.trackID) else { return "请先解锁片段所在的轨道。" }
        guard old.kind == .video || old.kind == .image || old.kind == .audio else { return "请选择一个视频、图片或音频片段。" }
        guard !old.isFreeze, !old.isReversed, old.ramp == nil else {
            return "请先取消这个片段的定格、倒放或曲线变速，再替换素材。"
        }
        guard old.duration.isFinite, old.duration > 0, old.speed.isFinite, old.speed > 0 else {
            return "原片段的时长或速度无效。"
        }
        return nil
    }

    init(project: Project, old: Clip, asset: MediaAsset, keepSourceIn: Bool) throws {
        if let reason = Self.unavailable(old, in: project) { throw Problem(reason) }
        var edited = old
        edited.assetID = asset.id
        switch (old.kind, asset.kind) {
        case (.video, .image), (.image, .image):
            edited.kind = .image
            edited.sourceStart = 0
            edited.speed = 1
            clip = edited
            requiresSpeedChange = false
            handleDuration = 0
            return
        case (.image, .video), (.video, .video): edited.kind = .video
        case (.audio, .audio) where asset.hasAudio: edited.kind = .audio
        default:
            throw Problem(old.kind == .audio ? "请为声音片段选择一个可播放的音频文件。" : "请为画面片段选择一个视频或图片文件。")
        }

        // Reserve the exact handles that are already in use, including linked sound.
        // Preserve the source rate and in point when the visible media fits.
        let lead: Double, tail: Double
        if old.kind == .audio {
            let sound = project.audioCrossfade(old)
            (lead, tail) = (sound.leadIn, sound.tailOut)
        } else {
            // Video seams can use held boundary frames. Never slow a replacement just to add handles.
            (lead, tail) = (0, 0)
        }
        handleDuration = lead + tail
        let span = old.duration + handleDuration
        let rate = old.kind == .image ? 1 : old.speed
        let retainIn = keepSourceIn && old.kind != .image
        guard asset.duration.isFinite, asset.duration > 0 else { throw Problem("无法读取新素材的时长。") }
        let maxRate = retainIn ? (asset.duration - old.sourceStart) / (old.duration + tail) : asset.duration / span
        guard maxRate >= 0.05 - 1e-10 else {
            throw Problem(retainIn
                ? "原入点之后的素材不足。请取消勾选「沿用原素材入点」，或选择更长的素材。"
                : "新素材过短，即使降到 0.05 倍速也无法保留整段时长与转场。请选择更长的素材。")
        }
        requiresSpeedChange = maxRate + 1e-9 < rate
        edited.speed = requiresSpeedChange ? max(0.05, maxRate) : rate
        edited.sourceStart = retainIn ? old.sourceStart : lead * edited.speed
        clip = edited
    }
}

extension EditorModel {
    /// Clicking the picture normally selects its linked sound too. Only the picture is
    /// replaced in that case. The sound has its own explicit context-menu command.
    private var studioReplaceTarget: Clip? {
        guard selection.count <= 2, !selection.isEmpty else { return nil }
        let chosen = selection.compactMap { project.clip($0) }
        if chosen.count == 1 { return chosen.first }
        guard chosen.count == 2, let link = chosen.first?.linkID, chosen.last?.linkID == link,
              chosen.contains(where: { $0.kind == .audio }) else { return nil }
        return chosen.first { $0.kind != .audio }
    }

    var canStudioReplaceSelected: Bool {
        guard let old = studioReplaceTarget else { return false }
        return importCount == 0 && StudioReplacement.unavailable(old, in: project) == nil
    }

    func studioReplaceSelected() {
        guard let old = studioReplaceTarget else { return }
        studioReplace(old.id)
    }

    func studioReplace(_ id: UUID) {
        guard importCount == 0, let old = project.clip(id) else { return }
        if let reason = StudioReplacement.unavailable(old, in: project) {
            showReplaceIssue(reason)
            return
        }
        pause()
        let source = project
        let path = fileURL
        let sound = old.kind == .audio
        let panel = NSOpenPanel()
        panel.title = sound ? "替换音频" : "替换画面"
        panel.prompt = "替换"
        let duration = Timecode.string(old.duration, fps: project.fps)
        let policy = sound ? "仅替换此段声音，保留音量、淡化和音效。" : "仅替换此段画面，保留转场、调色和原声。新视频的声音不会加入时间线。"
        panel.message = "「\(project.name(of: old))」 · \(duration)\n\(policy) 前后剪辑点保持不变。"
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = sound ? [.audio] + ["flac", "opus", "ogg"].compactMap { UTType(filenameExtension: $0) }
            : Self.importTypes.filter { !$0.conforms(to: .audio) }
        let keepIn = NSButton(checkboxWithTitle: "沿用原素材入点  \(Timecode.string(old.sourceStart, fps: project.fps))", target: nil, action: nil)
        if old.kind != .image, old.sourceStart > 0 {
            keepIn.sizeToFit()
            panel.accessoryView = keepIn
            panel.isAccessoryViewDisclosed = true
        }
        guard panel.runModal() == .OK, let url = panel.url?.standardizedFileURL else { return }
        let keep = keepIn.state == .on
        beginWaitingForFiles()
        Task { @MainActor in
            defer { endWaitingForFiles() }
            let asset: MediaAsset
            if let existing = source.assets.first(where: { $0.path == url.path && !media.isOffline($0) }) {
                guard existing.id != old.assetID else { return }
                asset = existing
            } else if var imported = await media.importFile(url) {
                imported.bookmark = Bookmark.make(url.path)
                asset = imported
            } else {
                showReplaceIssue("无法打开「\(url.lastPathComponent)」。请检查文件是否完整，或选择其他格式。")
                return
            }
            defer { if project.asset(asset.id) == nil { media.forget(asset.id) } }
            // MediaStore loads a still asynchronously; its first frame need not be cached yet.
            guard asset.kind == .image || !media.isOffline(asset) else {
                showReplaceIssue("无法解码「\(asset.name)」。请尝试其他素材。")
                return
            }
            do {
                guard project == source, fileURL == path else { throw StudioReplacement.Problem("工程已切换或时间线有修改，请重新选择片段。") }
                let edit = try StudioReplacement(project: source, old: old, asset: asset, keepSourceIn: keep)
                if edit.requiresSpeedChange {
                    let alert = NSAlert()
                    alert.messageText = "新素材不够长，要变速适配吗？"
                    let rate = String(format: "%.3g", edit.clip.speed)
                    let handles = edit.handleDuration > 0 ? "已为转场预留 \(Timecode.simple(edit.handleDuration))。" : ""
                    alert.informativeText = "新素材时长 \(Timecode.simple(asset.duration))，原片段时长 \(Timecode.simple(old.duration))。\(handles) 以 \(rate) 倍速播放，可以保留原剪辑点和相邻片段。"
                    alert.addButton(withTitle: "变速适配")
                    alert.addButton(withTitle: "取消").keyEquivalent = "\u{1b}"
                    guard alert.runModal() == .alertFirstButtonReturn else { return }
                }
                guard project == source, fileURL == path else { throw StudioReplacement.Problem("工程已更改，请重新选择片段。") }
                mutate { p in
                    guard let i = p.index(of: id), p.clips[i] == old, !p.isLocked(old.trackID) else { return }
                    if p.asset(asset.id) == nil { p.assets.append(asset) }
                    p.clips[i] = edit.clip
                }
            } catch { showReplaceIssue(error.localizedDescription) }
        }
    }

    private func showReplaceIssue(_ reason: String) {
        let alert = NSAlert()
        alert.messageText = "未替换素材"
        alert.informativeText = reason
        alert.addButton(withTitle: "好")
        alert.runModal()
    }

    func studioCutTransition(into id: UUID, kind: TransitionKind?) {
        studioApplyTransition(into: id, kind: kind)
    }
}
