import AppKit
import AVFoundation
import CoreImage
import Combine

/// A disposable render of a value copy. No temporary edits on the live timeline, player or undo stack.
struct StudioViewerDraft {
    enum Source: Equatable {
        case preset(StudioBin), transition, animation
    }
    let source: Source
    let name: String
    var project: Project
    var time: Double
    var motion: Range<Double>?
    var samples: [UUID: CGImage] = [:]

    var label: String { (samples.isEmpty ? "预览" : "示例预览") + " · " + name }

    /// Nothing can be applied in an empty project. Show the library's own landscape at viewer resolution.
    mutating func example(pair: Bool = false) {
        let track = Track(kind: .video)
        project.clips = []
        project.captions = nil
        project.videoTracks = [track]
        for i in 0..<(pair ? 2 : 1) {
            let id = UUID()
            let image = StudioThumbRenderer.landscape(dusk: i == 0, scale: 5)
            let canvas = CGRect(origin: .zero, size: size)
            let scale = max(canvas.width / image.extent.width, canvas.height / image.extent.height)
            let fill = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let centered = fill.transformed(by: .init(translationX: canvas.midX - fill.extent.midX,
                                                     y: canvas.midY - fill.extent.midY))
            samples[id] = TimelineCompositor.context.createCGImage(centered, from: canvas)
            project.clips.append(Clip(trackID: track.id, kind: .image, assetID: id, start: Double(i) * 6, duration: 6))
        }
        time = 0
    }

    var size: CGSize {
        let scale = min(1, (motion == nil ? 1280.0 : 960.0) / Double(max(1, max(project.width, project.height))))
        return CGSize(width: max(2, (Double(project.width) * scale / 2).rounded() * 2),
                      height: max(2, (Double(project.height) * scale / 2).rounded() * 2))
    }

    /// Keep the current frame whenever the target covers it. A distant selection is previewed in place.
    mutating func focus(start: Double, end: Double, animate: Bool, duration: Double = 2.4) {
        let frame = 1 / max(1, project.fps)
        if time < start || time >= end {
            time = animate ? start : (start + end) * 0.5
        }
        time = min(max(start, time), max(start, end - frame))
        if animate, end - start > frame {
            let lo = max(start, min(time, end - min(duration, end - start)))
            let hi = min(end, lo + duration)
            motion = lo..<hi
            time = (lo + hi) / 2
        }
    }
}

extension EditorModel {
    /// For preview only. Applying still requires an explicit selection and respects locked tracks.
    private func previewClip(accepts: (Clip) -> Bool) -> Clip? {
        for track in project.videoTracks.reversed() where !track.hidden {
            if let c = project.clips.first(where: {
                $0.trackID == track.id && $0.studioHidden != true && $0.start <= playhead && playhead < $0.end && accepts($0)
            }) { return c }
        }
        return nil
    }

    private func canPreview(_ clip: Clip) -> Bool {
        guard clip.studioHidden != true, project.track(clip.trackID)?.hidden == false else { return false }
        switch clip.kind {
        case .image: return media.still(clip.assetID) != nil
        case .video: return clip.assetID.flatMap { media.runtimes[$0]?.videoTrack } != nil
        case .solid, .text: return true
        case .audio: return false
        }
    }

    func studioTitle(_ ink: StudioInk, text: String) -> TextStyle {
        var style = TextStyle()
        style.string = text.isEmpty ? "输入文字" : text
        style.size = max(42, min(100, Double(project.width) / Double(max(project.height, 1)) * 145))
        ink.paint(&style)
        return style
    }

    func previewPreset(_ bin: StudioBin, card: StudioBin.Card, value: Double, text: String = "") {
        guard bin != .eq else { studioViewer.clear(); return }
        prepareViewer()
        var draft = StudioViewerDraft(source: .preset(bin), name: bin.rawValue + " · " + card.title,
                                      project: project, time: project.snapFrame(playhead))
        let code = card.code
        var clips = studioTargets(bin)
        if bin == .ink, studioCaptionInk, let ink = StudioInk.index[code],
           var captions = project.captions, !captions.hidden,
           let block = captionBlocks.first(where: { captionSelection.contains($0.id) })
                       ?? captionBlocks.first(where: { $0.start <= playhead && playhead < $0.end }) ?? captionBlocks.first {
            ink.paint(&captions.style)
            draft.project.captions = captions
            draft.focus(start: block.start, end: block.end, animate: false)
        } else if bin == .stickers || (bin == .ink && clips.isEmpty) {
            let style: TextStyle
            if bin == .stickers, let sticker = StudioSticker.all.first(where: { $0.title == code }) {
                style = sticker.style()
            } else if let ink = StudioInk.index[code] {
                style = studioTitle(ink, text: text)
            } else { return }
            let top = Track(kind: .video)
            draft.project.videoTracks.append(top)
            var title = Clip(trackID: top.id, kind: .text, start: draft.time, duration: bin == .stickers ? 2 : 3)
            title.text = style
            draft.project.clips.append(title)
        } else {
            if clips.isEmpty, let active = previewClip(accepts: bin.accepts) { clips = [active] }
            let target = clips.first { $0.start <= playhead && playhead < $0.end } ?? clips.first
            if target.map(canPreview) != true {
                draft.example()
                clips = draft.project.clips
            }
            guard let sample = draft.samples.isEmpty ? target : clips.first else { return }
            for c in clips {
                if let i = draft.project.index(of: c.id) {
                    bin.set(code, to: &draft.project.clips[i], value: value, remove: false)
                }
            }
            let pass = bin == .effects ? sample.studioPasses?.first { $0.key == code } : nil
            let animated = bin == .loop || (bin == .effects && StudioPictureFX.index[code]?.moving == true)
            draft.focus(start: sample.start + (pass?.start ?? 0) * sample.duration,
                        end: sample.start + (pass?.end ?? 1) * sample.duration, animate: animated,
                        duration: bin == .loop ? value : 2.4)
        }
        studioViewer.show(draft, media: media)
    }

    func previewTransition(_ kind: TransitionKind, into right: Clip?, seconds: Double) {
        prepareViewer()
        var draft = StudioViewerDraft(source: .transition, name: "转场 · " + kind.label, project: project, time: playhead)
        let a: Clip, b: Clip
        if let right, let left = project.previous(touching: right), canPreview(left), canPreview(right) {
            a = left
            b = right
        } else {
            draft.example(pair: true)
            a = draft.project.clips[0]
            b = draft.project.clips[1]
        }
        guard let i = draft.project.index(of: b.id) else { return }
        let limit = draft.project.studioSeamLimit(from: a, into: b)
        let frames = max(1, floor(min(seconds, limit) * draft.project.fps + 1e-6))
        let length = frames / draft.project.fps
        draft.project.clips[i].transitionIn = Transition(kind: kind, duration: length)
        guard let span = draft.project.transitionSpan(from: a, into: draft.project.clips[i]) else { return }
        draft.time = span.start + (span.end - span.start) * 0.4
        // Show the actual outgoing and incoming shots before repeating the cut.
        draft.motion = max(a.start, span.start - 0.32)..<min(b.end, span.end + 0.46)
        studioViewer.show(draft, media: media)
    }

    func previewAnimation(_ kind: StudioClipAnimation.Kind, incoming: Bool, clip: Clip?, seconds: Double) {
        prepareViewer()
        let name = (incoming ? "入场" : "出场") + " · " + kind.label(incoming: incoming)
        var draft = StudioViewerDraft(source: .animation, name: name, project: project, time: playhead)
        var target = clip ?? previewClip { $0.kind != .audio }
        if target.map(canPreview) != true {
            draft.example()
            target = draft.project.clips.first
        }
        guard let c = target, let i = draft.project.index(of: c.id) else { return }
        let length = min(c.duration, seconds)
        let effect = StudioClipAnimation(kind: kind, duration: length)
        if incoming { draft.project.clips[i].animationIn = effect }
        else { draft.project.clips[i].animationOut = effect }
        draft.time = incoming ? c.start + length * 0.6 : c.end - length * 0.6
        draft.motion = incoming ? c.start..<min(c.end, c.start + length + 0.4)
                                : max(c.start, c.end - length - 0.4)..<c.end
        studioViewer.show(draft, media: media)
    }

    private func prepareViewer() {
        if isPlaying { pause() }
        skim(to: nil)
        sourcePreview.clear()
    }
}


/// Only the viewer subscribes to frame changes. Dropping a request cannot publish an old frame over a new one.
@MainActor
final class StudioViewerPreview: ObservableObject {
    struct Frame {
        let label: String
        var image: CGImage?
        var failed = false
    }
    @Published private(set) var frame: Frame?
    private(set) var source: StudioViewerDraft.Source?
    private var job: Task<Void, Never>?

    deinit { job?.cancel() }

    func clear() {
        guard source != nil else { return }
        job?.cancel()
        job = nil
        source = nil
        frame = nil
    }

    func show(_ draft: StudioViewerDraft, media: MediaStore) {
        job?.cancel()
        source = draft.source
        let label = draft.label
        frame = Frame(label: label, image: frame?.image)
        let motion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : draft.motion
        job = Task { [weak self] in
            // Coalesce rapid gallery clicks and slider changes before preparing an AV composition.
            try? await Task.sleep(nanoseconds: 28_000_000)
            guard !Task.isCancelled else { return }
            if BaseVideo.track == nil { await BaseVideo.load() }
            guard !Task.isCancelled else { return }
            guard let timeline = CompositionBuilder.build(project: draft.project, media: media,
                      renderSize: draft.size, includeAudio: false, previewStills: draft.samples) else {
                self?.frame = Frame(label: label, failed: true)
                return
            }
            let step = timeline.videoComposition.frameDuration.seconds
            let start = max(0, min(timeline.duration - step, motion?.lowerBound ?? draft.time))
            let end = min(timeline.duration, motion?.upperBound ?? (start + step))
            let range = CMTimeRange(start: CompositionBuilder.time(start),
                                    duration: CompositionBuilder.time(max(step, end - start)))
            repeat {
                guard !Task.isCancelled else { return }
                let stream = StudioViewerStream(timeline: timeline, range: range)
                var startClock: Double?
                var firstTime = 0.0
                while !Task.isCancelled {
                    let value = await BlockingWork.run { stream.next() }
                    guard !Task.isCancelled else { return }
                    guard let (time, image) = value else {
                        if startClock == nil {
                            self?.frame = Frame(label: label, failed: true)
                            return
                        }
                        break
                    }
                    if startClock == nil {
                        startClock = ProcessInfo.processInfo.systemUptime
                        firstTime = time
                    }
                    let wait = (startClock ?? 0) + time - firstTime - ProcessInfo.processInfo.systemUptime
                    if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(min(1, wait) * 1_000_000_000)) }
                    guard !Task.isCancelled else { return }
                    self?.frame = Frame(label: label, image: image)
                    if motion == nil { return }
                }
                try? await Task.sleep(nanoseconds: 180_000_000)
            } while !Task.isCancelled
        }
    }
}

/// A single sequential video reader per pass, never reading the soundtrack or seeking the editor's player.
private final class StudioViewerStream {
    let timeline: BuiltTimeline
    let range: CMTimeRange
    private var reader: AVAssetReader?
    private var output: AVAssetReaderVideoCompositionOutput?
    private var lastTime = -Double.infinity
    private static let colorContext = CIContext(options: [.cacheIntermediates: false])

    init(timeline: BuiltTimeline, range: CMTimeRange) {
        self.timeline = timeline
        self.range = range
    }

    func next() -> (Double, CGImage)? {
        autoreleasepool {
            let hdr = timeline.scrubInstruction.hdr
            if reader == nil {
                guard let next = try? AVAssetReader(asset: timeline.composition) else { return nil }
                let track = AVAssetReaderVideoCompositionOutput(
                    videoTracks: timeline.composition.tracks(withMediaType: .video),
                    videoSettings: [kCVPixelBufferPixelFormatTypeKey as String:
                                    hdr ? kCVPixelFormatType_64RGBAHalf : kCVPixelFormatType_32BGRA])
                track.videoComposition = timeline.videoComposition
                track.alwaysCopiesSampleData = false
                guard next.canAdd(track) else { return nil }
                next.add(track)
                next.timeRange = range
                guard next.startReading() else { return nil }
                reader = next
                output = track
            }
            while let sample = output?.copyNextSampleBuffer() {
                let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                guard time.isFinite, time >= lastTime + 1 / 30.0 - 1e-5,
                      let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
                lastTime = time
                let image = CIImage(cvPixelBuffer: buffer)
                let ctx = hdr ? Self.colorContext : TimelineCompositor.context
                guard let cg = ctx.createCGImage(image, from: image.extent, format: .RGBA8,
                                                 colorSpace: TimelineCompositor.rec709) else { return nil }
                return (time, cg)
            }
            return nil
        }
    }
}
