import AVFoundation

/// Plan one non-rippling edit against the clicked video, independent of selection and groups.
enum StudioOriginalAudio {
    case unavailable(String)
    case ready(Track, [Clip])

    var enabled: Bool {
        if case .ready = self { return true }
        return false
    }

    var help: String {
        switch self {
        case .unavailable(let reason): return reason
        case .ready: return "按此视频的入点、出点和速度补回缺失的原声，自动对齐到空闲音轨，保留已有剪辑。"
        }
    }

    static func plan(for video: Clip, in project: Project, audioRange: CMTimeRange) -> Self {
        guard video.kind == .video, let asset = project.asset(video.assetID), asset.hasAudio else {
            return .unavailable("原素材不含音频。")
        }
        guard !project.isLocked(video.trackID) else { return .unavailable("请先解锁视频轨道。") }
        guard !video.isFreeze else { return .unavailable("定格画面没有对应的连续原声。") }
        guard video.speedRange.lo >= 1.0 / 32, video.speedRange.hi <= 32 else {
            return .unavailable("当前速度超出原声播放范围。")
        }

        // Audio may start late or end before the picture. Preserve the silence at either edge.
        let eps = 1e-6
        let a = audioRange.start.seconds, b = audioRange.end.seconds
        guard a.isFinite, b.isFinite, b > a else { return .unavailable("原素材没有可用的音频。") }
        let lo = video.playsBackwards ? asset.duration - b : a
        let hi = video.playsBackwards ? asset.duration - a : b
        let start = max(video.start, video.start + video.timelineSpan(from: video.sourceStart, to: lo))
        let end = min(video.end, video.start + video.timelineSpan(from: video.sourceStart, to: hi))
        guard end - start > eps else { return .unavailable("这段画面对应的原素材区间没有声音。") }

        // The reverse cache is a zero-based WAV. CompositionBuilder accounts for its length,
        // so only the first audio timestamp needs to be added back for delayed reverse sound.
        let offset = video.playsBackwards ? a : 0
        let ramp = offset == 0 ? video.ramp : video.ramp?.shifted(by: offset)
        let sounds = project.clips.filter { $0.kind == .audio && $0.start < end && $0.end > start }
        let aligned = sounds.filter { sound in
            guard sound.assetID == video.assetID, sound.playsBackwards == video.playsBackwards,
                  sound.speed == video.speed else { return false }
            let t = max(start, sound.start)
            let delta = sound.sourceTime(at: t) - video.sourceTime(at: t)
            return (sound.ramp == ramp && abs(delta - offset) < eps) ||
                   (sound.ramp == video.ramp && abs(delta) < eps)
        }.sorted { $0.start < $1.start }

        // A separated, split or muted original is still present. Only fill missing intervals.
        var gaps: [Range<Double>] = []
        var cursor = start
        for sound in aligned {
            if sound.start - cursor > eps { gaps.append(cursor..<sound.start) }
            cursor = max(cursor, sound.end)
        }
        if end - cursor > eps { gaps.append(cursor..<end) }
        guard !gaps.isEmpty else {
            return .unavailable("原声已在时间线上并已对齐。若听不到，请检查音频片段和轨道的静音、隐藏或独奏状态。")
        }

        // Avoid mix automation in both directions, as well as locked and occupied lanes.
        let triggers = Set(project.audioTracks.compactMap(\.duckUnder))
        let occupied = Set(sounds.filter { sound in
            gaps.contains { $0.lowerBound < sound.end - eps && $0.upperBound > sound.start + eps }
        }.map(\.trackID))
        let track = project.audioTracks.first {
            !$0.locked && !$0.hidden && project.isAudible($0) && $0.gainDB == 0 &&
            $0.duckUnder == nil && !triggers.contains($0.id) && !occupied.contains($0.id)
        } ?? Track(kind: .audio)

        // Independent audio avoids touching existing A/V links, crossfades and video effects.
        let clips = gaps.map { gap in
            Clip(trackID: track.id, kind: .audio, assetID: asset.id,
                 start: gap.lowerBound, duration: gap.upperBound - gap.lowerBound,
                 sourceStart: video.sourceTime(at: gap.lowerBound) + offset, speed: video.speed,
                 reversedFrom: video.reversedFrom, reversed: video.reversed, ramp: ramp)
        }
        return .ready(track, clips)
    }
}

extension EditorModel {
    func studioOriginalAudio(for id: UUID) -> StudioOriginalAudio {
        guard let video = project.clip(id), let asset = project.asset(video.assetID), asset.hasAudio else {
            return .unavailable("原素材不含音频。")
        }
        guard let runtime = media.runtimes[asset.id], runtime.audioTrack != nil else {
            return .unavailable(media.opening.contains(asset.id) ? "原素材正在加载，请稍后重试。" : "无法读取原声，请检查原素材是否在线。")
        }
        return .plan(for: video, in: project, audioRange: runtime.audioRange)
    }

    func studioRestoreOriginalAudio(for id: UUID) {
        // Revalidate at click time. Do not use insert/resolveOverlaps, which can trim other clips.
        guard case let .ready(track, clips) = studioOriginalAudio(for: id) else { return }
        mutate { p in
            if p.track(track.id) == nil { p.audioTracks.append(track) }
            p.clips.append(contentsOf: clips)
        }
    }
}
