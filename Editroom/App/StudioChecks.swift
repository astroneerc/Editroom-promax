import Foundation
import CoreMedia

/// Local, in-memory regression check. It never writes a project or starts a GUI session.
@MainActor enum StudioChecks {
    static func run(_ path: String) {
        func expect(_ value: Bool, _ what: String) {
            if !value { fputs("FAILED: " + what + "\n", stderr); exit(1) }
        }
        func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.000001 }
        do {
            let url = URL(fileURLWithPath: path)
            let file = try Data(contentsOf: url)
            let original = try JSONDecoder().decode(SavedDocument.self, from: file).project
            guard let first = original.videoTracks.first,
                  let asset = original.assets.first(where: { $0.kind == .audio }) else {
                fputs("Use the regression fixture with a video track and audio asset.\n", stderr)
                exit(1)
            }
            let primary = original.clips.filter { $0.trackID == first.id }.sorted { $0.start < $1.start }
            expect(!primary.isEmpty, "fixture has at least one video clip")
            var checked = 0
            for cut in primary {
                var p = original
                p.studioRipple(StudioCuts([cut.start..<cut.end]), acrossTracks: true)
                p.sanitize()
                expect(!p.clips.contains { $0.id == cut.id }, "deleted V1 clip")
                let byTrack = Dictionary(grouping: p.clips, by: \.trackID)
                for old in original.clips where !original.isLocked(old.trackID) {
                    for t in [old.start + 0.00001, old.start + 0.5 * old.duration, old.end - 0.00001] where t < cut.start || t >= cut.end {
                        let next = t < cut.start ? t : t - cut.duration
                        let candidates = byTrack[old.trackID] ?? []
                        let kept = candidates.contains { new in
                            new.start <= next + 1e-8 && next < new.end + 1e-8 &&
                            new.assetID == old.assetID && new.kind == old.kind &&
                            (!old.playsSource || near(new.sourceTime(at: next), old.sourceTime(at: t)))
                        }
                        expect(kept, "source sync at \(t) after deleting \(cut.start)-\(cut.end)")
                        checked += 1
                    }
                }
            }
            print("V1 cuts \(primary.count) · checked media times \(checked)")
            let m = EditorModel(slot: "studioCheck", background: true)
            let mag = m.studioMagnet, link = m.studioLink
            m.studioMagnet = true
            m.studioLink = true
            m.mutate { $0 = original }
            let before = m.project
            let mid = primary[primary.count / 2]
            m.selection = [mid.id]
            m.deleteSelected()
            let after = m.project
            expect(near(after.duration, before.duration - mid.duration), "duration")
            m.undo()
            expect(m.project == before, "whole-project undo")
            m.redo()
            expect(m.project == after, "whole-project redo")
            let data = try JSONEncoder().encode(SavedDocument(project: after))
            let readback = try JSONDecoder().decode(SavedDocument.self, from: data)
            expect(readback.project == after, "project serialization")
            print("Project delete / undo / redo / save roundtrip OK")
            var demo = Project()
            let v1 = demo.videoTracks[0].id, v2 = demo.videoTracks[1].id
            let a1 = demo.audioTracks[0].id, a2 = demo.audioTracks[1].id
            demo.audioTracks[0].muted = true
            demo.audioTracks[1].locked = true
            demo.videoTracks[1].hidden = true
            let main = (0..<5).map { i in Clip(trackID: v1, kind: .solid, start: Double(i) * 2, duration: 2) }
            demo.assets = [asset]
            let group = UUID()
            let sound = Clip(trackID: a1, kind: .audio, assetID: asset.id, start: 0, duration: 10, linkID: group)
            let fixed = Clip(trackID: a2, kind: .audio, assetID: asset.id, start: 0, duration: 10)
            let text = Clip(trackID: v2, kind: .text, start: 1, duration: 4, linkID: group)
            let still = Clip(trackID: v2, kind: .image, start: 8.5, duration: 1.5)
            demo.clips = main + [sound, fixed, text, still]
            demo.markers = [Marker(time: 2.3, name: "drop"), Marker(time: 8.5, name: "keep")]
            demo.inPoint = 2.5
            demo.outPoint = 8.5
            demo.addCaptions([sound.id])
            m.mutate { $0 = demo }
            m.selection = [main[1].id, main[3].id]
            m.deleteSelection()
            let p = m.project
            expect(p.clips.contains(fixed), "locked audio")
            expect(p.clips.filter { $0.trackID == a1 }.map(\.sourceStart).sorted() == [0,4,8], "muted audio splices")
            expect(p.clips.first { $0.id == still.id }?.start == 4.5, "hidden image")
            let right = p.clips.first { $0.kind == .text && $0.start == 2 }
            expect(right?.duration == 1 && right?.linkID != nil && right?.linkID != group && right?.linkID == p.clips.first { $0.trackID == a1 && $0.start == 2 }?.linkID, "title split links")
            expect(p.markers?.count == 1 && p.markers?.first?.time == 4.5 && p.inPoint == 2 && p.outPoint == 4.5, "markers and range")
            let words = [1,3,5,7,9].map { Transcript.Word(start: Double($0), end: Double($0)+0.4, text: String($0)) }
            let blocks = CaptionLayout.blocks(p) { _ in Transcript(words: words, language: "zh") }
            expect(blocks.map(\.start) == [1,3,5] && blocks.map(\.text) == ["1","5","9"], "spoken captions")
            m.undo()
            let whole = m.project
            m.selection = [main[1].id, sound.id]
            m.deleteSelected()
            expect(!m.project.clips.contains { $0.trackID == a1 || $0.kind == .text } && m.project.clips.contains(fixed), "multi-select across V1")
            m.undo()
            m.selection = [still.id]
            m.deleteSelection()
            expect(m.project.clips == whole.clips.filter { $0.id != still.id }, "overlay only")
            m.undo()
            m.studioMagnet = false
            m.selection = [main[1].id]
            m.deleteSelected()
            expect(m.project.clips == whole.clips.filter { $0.id != main[1].id }, "ordinary delete")
            m.deleteGap(on: v1, at: 3)
            expect(m.project.clips.first { $0.id == still.id }?.start == 6.5, "close existing gap")
            m.undo()
            m.undo()
            m.studioMagnet = true
            m.studioLink = false
            m.selection = [main[1].id]
            m.deleteSelected()
            expect(m.project.clips.first { $0.id == main[2].id }?.start == 2 && m.project.clips.contains(still), "V1 alone")
            m.studioMagnet = mag
            m.studioLink = link
            // No spare frames required. Both sides must contribute at the edit.
            var pair = Project()
            let video = pair.videoTracks[0].id
            let a = Clip(trackID: video, kind: .video, start: 0, duration: 2)
            let b = Clip(trackID: video, kind: .video, start: 2, duration: 2)
            let third = Clip(trackID: video, kind: .video, start: 4, duration: 2)
            let voice = Clip(trackID: pair.audioTracks[0].id, kind: .audio, start: 0, duration: 6)
            pair.clips = [a,b,third,voice]
            m.mutate { $0 = pair }
            m.selection = [a.id]
            m.studioSelectSeam(into: b.id)
            expect(m.selection.isEmpty && m.studioSeamID == b.id, "independent seam focus")
            for kind in TransitionKind.allCases {
                m.studioApplyTransition(into: b.id, kind: kind, duration: 1.2)
                let p = m.project
                let actual = p.clip(b.id)!
                let r = p.transitionSpan(from:a, into:actual)!
                expect(near(r.start,1.4) && near(r.end,2.6), "centred \(kind)")
                if kind != .dipToBlack {
                    expect(near(p.transitionPlan(a).tailOut,0.6) && near(p.transitionPlan(actual).leadIn,0.6), "overlap \(kind)")
                }
                expect(p.duration == 6 && p.clip(voice.id) == voice && p.clip(third.id) == third, "preserve trims and sound")
            }
            m.deleteSelected()
            expect(m.project == pair, "delete transition only")
            m.undo()
            expect(m.project.clip(b.id)?.transitionIn != nil, "undo transition removal")
            m.redo()
            m.selection = [a.id, voice.id]
            m.studioToggleGroup()
            let grouped = m.project
            expect(grouped.studioExpandedGroups([a.id]) == [a.id, voice.id], "group")
            m.studioToggleHidden()
            expect(m.project.clip(a.id)?.studioHidden == true && m.project.clip(voice.id)?.studioHidden == true && m.project.duration == 6, "disable")
            m.studioToggleHidden()
            expect(m.project == grouped, "restore")
            m.studioToggleMute()
            expect(m.project.clip(a.id)?.studioMuted == nil && m.project.clip(voice.id)?.studioMuted == true, "mute only sound")
            m.undo()
            m.studioToggleGroup()
            expect(m.project == pair, "ungroup")
            m.selection = [a.id]
            m.duplicateSelection()
            expect(m.project.clip(b.id)?.start == 4 && m.project.clip(third.id)?.start == 6, "insert duplicate")
            m.undo()
            expect(m.project == pair, "undo duplicate")
            print("Studio seams \(TransitionKind.allCases.count) · delete/undo · no ripple · group · disable · mute · safe duplicate OK")
            m.selection = [a.id]
            m.studioGeometry(.rotate)
            m.studioGeometry(.flipY)
            m.studioGeometry(.fill)
            let tf = m.project.clip(a.id)?.transform
            expect(tf?.studioTurns == 1 && tf?.studioFlipY == true && tf?.studioFill == true, "rotate flip and fill")
            m.studioGeometry(.reset)
            m.studioGeometry(.fit)
            expect(m.project == pair, "framing reset")
            let cues = [StudioSRT.Cue(startMS: 110, endMS: 1190, text: "测试一\nLine 2"),
                        StudioSRT.Cue(startMS: 500, endMS: 1500, text: "第二条"),
                        StudioSRT.Cue(startMS: 1190, endMS: 1280, text: "贴边")]
            let read = try StudioSRT.parse(StudioSRT.encode(cues))
            var subtitled = pair
            let ids = subtitled.studioAddSubtitles(read, name: "Test")
            expect(read == cues && ids.count == 3 && StudioSRT.lanes(read).count == 2, "SRT")
            expect(subtitled.clips.filter { !ids.contains($0.id) } == pair.clips, "SRT independent tracks")
            let persisted = try JSONDecoder().decode([TransitionKind].self, from: JSONEncoder().encode(TransitionKind.allCases))
            expect(persisted == TransitionKind.allCases && persisted.count == 514, "save/load each effect")
            print("Transforms · overlapping bilingual SRT · catalogue serialization OK")
            // Presets share stable keys with the Windows preview.
            expect(StudioPictureFX.index.count == 98 && StudioInk.index.count == 80 &&
                   BuiltInLook.all.count == 48 && StudioSticker.all.count == 54 &&
                   StudioClipAnimation.Kind.allCases.count == 28 && StudioLoop.keys.count == 12 &&
                   StudioEQ.all.count == 18, "studio catalogue sizes")
            for bin in StudioBin.allCases {
                expect(Set(bin.cards.map(\.code)).count == bin.cards.count, "unique preset keys")
            }
            for ink in StudioInk.all {
                var style = TextStyle()
                style.string = "时间线"
                let initial = style
                ink.paint(&style)
                style.removeStudioInk()
                expect(style == initial, "restore title after \(ink.title)")
                var caption = CaptionStyle()
                ink.paint(&caption)
                caption.removeStudioInk()
                expect(caption == CaptionStyle(), "restore caption after \(ink.title)")
            }
            var decorated = Clip(trackID: first.id, kind: .solid, start: 0, duration: 2)
            decorated.studioPasses = [StudioPass(key: "snow", amount: 90, fromAmount: 10),
                                      StudioPass(key: "cinema", amount: 72)]
            decorated.studioLoop = StudioLoop(key: "悬浮", period: 1.35)
            let restored = try JSONDecoder().decode(Clip.self, from: JSONEncoder().encode(decorated))
            expect(decorated == restored && near(restored.studioPasses![0].value(0.5), 0.5),
                   "round-trip ordered passes, interpolated strength and loop")
            print("Preset catalogues · title and caption restoration · picture stack OK")
            // Auditioning presets must never enter history or change the timeline, even before a frame arrives.
            let review = EditorModel(slot: "viewerReview", background: true)
            var shots = Project()
            let leftShot = Clip(trackID: shots.videoTracks[0].id, kind: .solid, start: 0, duration: 2)
            let rightShot = Clip(trackID: leftShot.trackID, kind: .solid, start: 2, duration: 1)
            shots.clips = [leftShot, rightShot]
            review.mutate { $0 = shots }
            let unedited = review.project
            review.selection = [leftShot.id]
            review.previewPreset(.stickers, card: StudioBin.stickers.cards[0], value: 100)
            expect(review.studioViewer.source == .preset(.stickers), "sticker viewer")
            review.previewTransition(.dissolve, into: rightShot, seconds: 4)
            expect(review.studioViewer.source == .transition, "replace preview with a transition")
            expect(review.project == unedited && review.playhead == 0 && review.selection == [leftShot.id],
                   "preview preserves shots, playhead and selection")
            review.seek(to: 1)
            expect(review.studioViewer.frame == nil, "seek ends review")
            review.previewPreset(.effects, card: StudioBin.effects.cards[0], value: 80)
            review.studioUse(.stickers, code: StudioBin.stickers.cards[0].code, value: 100)
            expect(review.studioViewer.frame == nil && review.project.clips.count == 3, "one committed sticker")
            review.undo()
            expect(review.project == unedited, "single undo restores pre-preview edit")
            print("Viewer preview · cancel on seek · single undo OK")

            // Restoring an original soundtrack must preserve audio already in sync.
            var edit = Project()
            let media = MediaAsset(path: "fixture.mov", name: "fixture.mov", kind: .video,
                                   duration: 10, width: 1920, height: 1080, fps: 30, hasAudio: true)
            edit.assets = [media]
            let picture = Clip(trackID: edit.videoTracks[0].id, kind: .video, assetID: media.id,
                               start: 1, duration: 4, sourceStart: 2, speed: 2)
            let kept = Clip(trackID: edit.audioTracks[0].id, kind: .audio, assetID: media.id,
                            start: 2, duration: 1, sourceStart: 4, speed: 2)
            edit.clips = [picture, kept]
            let range = CMTimeRange(start: .zero, duration: CMTime(value: 10, timescale: 1))
            guard case let .ready(_, fills) = StudioOriginalAudio.plan(for: picture, in: edit, audioRange: range) else {
                fputs("FAILED: restore missing audio\n", stderr)
                exit(1)
            }
            expect(fills.map(\.start) == [1, 3] && fills.map(\.duration) == [1, 2] &&
                   fills.map(\.sourceStart) == [2, 6], "partial audio restoration at double speed")
            edit.clips += fills
            expect(!StudioOriginalAudio.plan(for: picture, in: edit, audioRange: range).enabled,
                   "no duplicate original audio")
            print("Original audio gaps · source offsets · duplicate protection OK")
            let reread = try Data(contentsOf: url)
            expect(reread == file, "source project untouched")
            print("Checks passed · locked / muted / overlays / captions / linked split / gap / markers / toggles")
            exit(0)
        } catch { fputs("Test error: \(error)\n", stderr); exit(1) }
    }
}
