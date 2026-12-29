import Foundation

/// Half-open edit intervals, measured in project seconds. Keep subframe cuts from imported timelines.
struct StudioCuts {
    var spans: [Range<Double>] = []
    init(_ inputs: [Range<Double>]) {
        for r in inputs.sorted(by: { $0.lowerBound < $1.lowerBound }) where r.countSeconds > 1e-6 {
            if let prev = spans.last, r.lowerBound <= prev.upperBound + 1e-7 {
                spans[spans.count - 1] = prev.lowerBound..<max(prev.upperBound, r.upperBound)
            } else { spans.append(r) }
        }
    }
    func projectTime(_ t: Double) -> Double {
        max(0, t - spans.reduce(0.0) { acc, r in acc + max(0, min(t, r.upperBound) - r.lowerBound) })
    }
}
private extension Range where Bound == Double {
    var countSeconds: Double { upperBound - lowerBound }
}

extension Project {
    func studioGaps() -> [Range<Double>] {
        guard let main = videoTracks.first, !main.locked else { return [] }
        let ordered = clips.filter { $0.trackID == main.id }.sorted { $0.start < $1.start }
        var gaps = [Range<Double>]()
        var end = ordered.first?.start ?? 0
        for c in ordered {
            if c.start - end > 1e-6 { gaps.append(end..<c.start) }
            end = max(end, c.end)
        }
        return gaps
    }

    /// A single sync operation, including muted/hidden tracks. Derived captions are computed
    /// from the retained source times of the surviving speech clips.
    mutating func studioRipple(_ cuts: StudioCuts, acrossTracks: Bool) {
        guard let main = videoTracks.first, !main.locked, !cuts.spans.isEmpty else { return }
        let moving = Set((videoTracks + audioTracks).filter { !$0.locked && (acrossTracks || $0.id == main.id) }.map(\.id))
        for span in cuts.spans.reversed() {
            let a = span.lowerBound, b = span.upperBound
            var result = [Clip]()
            result.reserveCapacity(clips.count)
            var splitLinks: [UUID: UUID] = [:]
            for c in clips {
                if !moving.contains(c.trackID) || c.end <= a + 1e-7 { result.append(c); continue }
                if c.start >= b - 1e-7 {
                    var shifted = c
                    shifted.start = max(a, c.start - span.countSeconds)
                    if shifted.start < 1e-7 { shifted.transitionIn = nil }
                    result.append(shifted)
                    continue
                }
                let keepLeft = c.start < a - 1e-6
                if keepLeft {
                    var left = c
                    left.fadeOut = 0
                    left.animationOut = nil
                    left.trimTail(to: a)
                    result.append(left)
                }
                if c.end > b + 1e-6 {
                    var right = c
                    if keepLeft {
                        right.id = UUID()
                        if let old = c.linkID {
                            let link = splitLinks[old] ?? UUID()
                            splitLinks[old] = link
                            right.linkID = link
                        }
                    }
                    right.fadeIn = 0
                    right.animationIn = nil
                    right.transitionIn = nil
                    right.trimHead(to: b)
                    right.start = a
                    result.append(right)
                }
            }
            clips = result
        }
        guard acrossTracks else { return }
        markers = markers?.compactMap { m in
            guard !cuts.spans.contains(where: { $0.contains(m.time) }) else { return nil }
            var n = m
            n.time = cuts.projectTime(m.time)
            return n
        }
        inPoint = inPoint.map(cuts.projectTime)
        outPoint = outPoint.map(cuts.projectTime)
        if let start = inPoint, let end = outPoint, end <= start + 1e-7 {
            inPoint = nil
            outPoint = nil
        }
    }
}

extension EditorModel {
    @discardableResult
    func studioDelete(_ ids: Set<UUID>, force: Bool) -> Bool {
        guard studioMagnet || force, let main = project.videoTracks.first, !main.locked else { return false }
        let selected = project.clips.filter { ids.contains($0.id) }
        let ranges = selected.filter { $0.trackID == main.id }.map { $0.start..<$0.end }
        guard !ranges.isEmpty else { return false }
        // When there are no followers, native ripple also handles a linked A/V pair.
        if !studioLink {
            let v1 = Set(selected.filter { $0.trackID == main.id }.map(\.id))
            let pairs = project.unlocked(project.linked(v1))
            mutate { p in
                p.remove(ids: ids.subtracting(pairs), ripple: false)
                p.remove(ids: pairs, ripple: true)
            }
            return true
        }
        let cuts = StudioCuts(ranges)
        // Remove explicitly selected clips once, even if they cross a V1 cut.
        // The remaining material only loses the union of the selected V1 times.
        studioClose(cuts, discard: ids)
        return true
    }

    func studioClose(_ cuts: StudioCuts, discard: Set<UUID> = []) {
        guard !cuts.spans.isEmpty, project.videoTracks.first?.locked == false else { return }
        if !studioLink, let main = project.videoTracks.first {
            mutate { p in
                for r in cuts.spans.reversed() {
                    p.pullLeft(on: main.id, from: r.upperBound, by: r.countSeconds)
                }
            }
            return
        }
        let target = cuts.projectTime(playhead)
        let resume = isPlaying
        if resume { pause() }
        mutate { p in
            if !discard.isEmpty { p.remove(ids: discard, ripple: false) }
            p.studioRipple(cuts, acrossTracks: true)
        }
        seek(to: min(project.duration, target))
        if resume { play() }
    }

    func studioCloseGap() {
        guard let track = project.videoTracks.first, !track.locked else { return }
        deleteGap(on: track.id, at: playhead)
    }
}

/// Recomputed from the unmodified timeline during the drag. The canvas uses
/// the same changes for its ghosts, caption layout and single undoable commit.
struct StudioTrimPreview {
    var delta = 0.0
    var changed: [UUID: Clip] = [:]
    var removed: Set<UUID> = []
    fileprivate var points: [Double] = []
    fileprivate var shift = 0.0

    func apply(to project: inout Project) {
        guard delta != 0 else { return }
        for i in project.clips.indices {
            if let c = changed[project.clips[i].id] { project.clips[i] = c }
        }
        guard !points.isEmpty else { return }
        // Like the clips, markers on a cut belong to its following material.
        // Keep a marker in a shortened tail at the resulting seam.
        func adjusted(_ time: Double) -> Double {
            var t = time
            for cut in points.reversed() {
                if t >= cut - 1e-7 { t += shift }
                else if shift < 0 { t = min(t, cut + shift) }
            }
            return max(0, t)
        }
        project.markers = project.markers?.map { m in
            var result = m
            result.time = adjusted(m.time)
            return result
        }
        project.inPoint = project.inPoint.map(adjusted)
        project.outPoint = project.outPoint.map(adjusted)
        if let a = project.inPoint, let b = project.outPoint, b <= a + 1e-7 {
            project.inPoint = nil
            project.outPoint = nil
        }
    }
}

extension Project {
    /// A magnetic edge edit holds the clip's timeline start fixed. Each V1
    /// edge contributes its duration change once, even with linked sound.
    /// Unlike sticky edges, intentional gaps after the edit travel intact.
    func studioMagneticTrim(originals: [Clip], left: Bool, delta: Double, acrossTracks: Bool) -> StudioTrimPreview {
        guard let main = videoTracks.first, !main.locked, delta.isFinite else { return StudioTrimPreview() }
        let unlockedTracks = Set((videoTracks + audioTracks).filter { !$0.locked }.map(\.id))
        let ids = linked(Set(originals.map(\.id)))
        let selected = clips.filter { ids.contains($0.id) && unlockedTracks.contains($0.trackID) }
        let mainEdges = selected.filter { $0.trackID == main.id }.map(\.end).sorted()
        guard !mainEdges.isEmpty else { return StudioTrimPreview() }

        // Only media handles and minimum duration constrain the drag. An
        // adjacent clip is a follower, not a zero-width handle.
        let minLength = max(Project.minClip, 1 / fps)
        var d = delta
        for c in selected {
            let removable = max(0, c.duration - minLength)
            if left {
                d = min(d, removable)
                if c.playsSource { d = max(d, -max(0, c.timelineSpan(from: 0, to: c.sourceStart))) }
            } else {
                d = max(d, -removable)
                if let limit = sourceLimit(c) {
                    d = min(d, max(0, c.timelineSpan(from: c.sourceStart, to: limit) - c.duration))
                }
            }
        }
        guard abs(d) > 1e-7 else { return StudioTrimPreview() }
        let shift = left ? -d : d
        var edit = StudioTrimPreview(delta: d, points: acrossTracks ? mainEdges : [], shift: shift)
        let local = Dictionary(grouping: selected, by: \.trackID)
        let tracks = Dictionary(grouping: clips.indices, by: { clips[$0].trackID })
        for (track, indices) in tracks where unlockedTracks.contains(track) {
            let edges = acrossTracks ? mainEdges : (local[track] ?? []).map(\.end).sorted()
            guard !edges.isEmpty else { continue }
            let row = indices.sorted { clips[$0].start < clips[$1].start }
            var passed = 0
            var reserved = 0.0
            var starts: [Double] = []
            starts.reserveCapacity(row.count)
            for index in row {
                let c = clips[index]
                while passed < edges.count && edges[passed] <= c.start + 1e-7 { passed += 1 }
                // In a very dense follower track, reserve at least one frame
                // per clip rather than dropping a shot to make room.
                let length = ids.contains(c.id) ? c.duration + shift : min(minLength, c.duration)
                starts.append(max(reserved, c.start + Double(passed) * shift))
                reserved += length
            }

            // A long unbound soundtrack straddling the cut stays intact.
            // Only if a shifted neighbour actually collides do we need to
            // shorten its predecessor, and then only by the overlap.
            var boundary = Double.infinity
            for pos in row.indices.reversed() {
                let c = clips[row[pos]]
                let trimming = ids.contains(c.id)
                let minimum = trimming ? c.duration + shift : min(minLength, c.duration)
                let start = max(0, min(starts[pos], boundary - minimum))
                if !trimming, abs(start - c.start) < 1e-8, c.end <= boundary + 1e-7 {
                    boundary = c.start
                    continue
                }
                var updated = c
                if trimming {
                    if left { updated.trimHead(to: c.start + d) }
                    else { updated.trimTail(to: c.end + d) }
                }
                updated.start = start
                if updated.end > boundary + 1e-7 { updated.trimTail(to: boundary) }
                edit.changed[c.id] = updated
                boundary = updated.start
            }
        }
        return edit
    }
}
