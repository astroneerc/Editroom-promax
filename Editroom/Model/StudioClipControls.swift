import Foundation

extension EditorModel {
    private var studioPicks: [Clip] {
        guard !selection.isEmpty else { return [] }
        let ids = project.unlocked(project.studioExpandedGroups(selection))
        return project.clips.filter { ids.contains($0.id) }
    }
    var studioCanHide: Bool { !studioPicks.isEmpty }
    var studioCanMute: Bool { studioPicks.contains { $0.kind == .audio } }
    var studioHiddenSelection: Bool {
        let picks = studioPicks
        return !picks.isEmpty && picks.allSatisfy { $0.studioHidden == true }
    }
    var studioMutedSelection: Bool {
        let audio = studioPicks.filter { $0.kind == .audio }
        return !audio.isEmpty && audio.allSatisfy { $0.studioMuted == true }
    }
    func studioToggleHidden() { studioToggleState(onlySound: false) }
    func studioToggleMute() { studioToggleState(onlySound: true) }
    private func studioToggleState(onlySound: Bool) {
        let picks = studioPicks.filter { !onlySound || $0.kind == .audio }
        guard !picks.isEmpty else { return }
        let ids = Set(picks.map(\.id))
        let key: WritableKeyPath<Clip, Bool?> = onlySound ? \.studioMuted : \.studioHidden
        let next: Bool? = picks.allSatisfy { $0[keyPath: key] == true } ? nil : true
        mutate { p in
            for i in p.clips.indices where ids.contains(p.clips[i].id) { p.clips[i][keyPath: key] = next }
        }
    }

    /// Duplicate never overwrites the next shot. At a V1 insert, carry the
    /// cut through unlocked lanes only while global following is enabled.
    func studioInsertCopy(_ copies: [Clip], at time: Double, width: Double) {
        guard width > 1e-6, !copies.isEmpty else { return }
        let picked = Set(copies.map(\.trackID))
        let all = studioLink && project.videoTracks.first.map { picked.contains($0.id) } == true
        mutate { p in
            let tracks = Set((p.videoTracks + p.audioTracks).filter { !$0.locked && (all || picked.contains($0.id)) }.map(\.id))
            let crossing = Set(p.clips.filter { tracks.contains($0.trackID) && $0.start < time && $0.end > time }.map(\.id))
            p.split(ids: crossing, at: time)
            for i in p.clips.indices where tracks.contains(p.clips[i].trackID) && p.clips[i].start >= time - 1e-7 {
                p.clips[i].start += width
            }
            if all {
                p.markers = p.markers?.map { m in var n = m; if n.time >= time { n.time += width }; return n }
                if let a = p.inPoint, a >= time { p.inPoint = a + width }
                if let b = p.outPoint, b >= time { p.outPoint = b + width }
            }
            p.clips.append(contentsOf: copies)
            p.materializeTokens()
        }
        selection = Set(copies.map(\.id))
    }
}
