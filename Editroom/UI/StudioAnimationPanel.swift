import SwiftUI
import CoreImage

/// Single-clip motion lives here. The separate transition library edits shared cuts.
struct StudioAnimationPanel: View {
    typealias Kind = StudioClipAnimation.Kind
    @ObservedObject var model: EditorModel
    @State private var sideIndex=0
    private var incoming: Bool { sideIndex==0 }
    @State private var pick = Kind.fade
    @State private var hover: Kind?
    @State private var frames = 15

    private var selected: [Clip] {
        let tracks = Set(model.project.videoTracks.filter { !$0.locked && !$0.hidden }.map(\.id))
        return model.project.clips.filter { model.selection.contains($0.id) && tracks.contains($0.trackID) }
    }
    private var target: Clip? {
        let items = selected
        return items.count == 1 ? items.first : nil
    }
    private var existing: StudioClipAnimation? { incoming ? target?.animationIn : target?.animationOut }
    private var fps: Double { max(model.project.fps, 1) }
    private var side: String { incoming ? "入场" : "出场" }
    private var available: Int {
        guard let c = target else { return Int(3 * fps) }
        let opposite = incoming ? c.animationOut : c.animationIn
        return max(0, Int(floor((c.duration - (opposite?.duration ?? 0)) * fps + 1e-6)))
    }
    private var frameCount: Int { min(max(1, available), max(1, frames)) }
    private var seconds: Double { Double(frameCount) / fps }

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                Picker("动画位置", selection: $sideIndex) {
                    Text("入场").tag(0)
                    Text("出场").tag(1)
                    Text("循环").tag(2)
                }.labelsHidden().pickerStyle(.segmented).controlSize(.small).padding(.horizontal,10).padding(.top,7)
                if sideIndex==2 {
                    StudioPresetPanel(model:model,bin:.loop)
                } else {
                VStack(alignment: .leading, spacing: 7) {
                    if let c = target {
                        HStack(spacing: 4) {
                            Image(systemName: "rectangle")
                            Text(model.project.name(of: c)).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 1)
                            Button {
                                let t = incoming ? c.start : c.end - seconds
                                model.seek(to: max(c.start, t))
                            } label: {
                                Image(systemName: "scope").frame(width: 20, height: 16)
                            }
                            .buttonStyle(.plain).help("定位到动画起点")
                        }
                        .help(model.project.name(of: c))
                    } else {
                        Text(selected.count > 1 ? "一次请选择一个画面片段" : "请选择一个未锁定的画面片段")
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                .font(.system(size: 11)).foregroundStyle(Theme.textDim)
                .padding(.horizontal, 10).padding(.vertical, 8)
                gallery
                Divider()
                controls
                }
            }
        }
        .onChange(of: target?.id, initial: true) { _, _ in restoreChoice() }
        .onChange(of: sideIndex) { _, _ in model.studioViewer.clear(); restoreChoice() }
        .onChange(of: seconds) { _, seconds in
            if model.studioViewer.source == .animation {
                model.previewAnimation(pick, incoming: incoming, clip: target, seconds: seconds)
            }
        }
        .onChange(of: existing) { _, _ in restoreChoice() }
    }

    private var gallery: some View {
        let poster = target?.assetID.flatMap { model.media.posters[$0] }
        return ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 76, maximum: 144), spacing: 8)], spacing: 8) {
                ForEach(Kind.allCases, id: \.self) { kind in
                    Button {
                        pick = kind
                        model.previewAnimation(kind, incoming: incoming, clip: target, seconds: seconds)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            StudioAnimationTile(kind: kind, incoming: incoming, poster: poster,
                                                play: hover == kind, duration: seconds)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(pick == kind ? Theme.accent : (hover == kind ? Theme.text : Theme.stroke),
                                                  lineWidth: pick == kind ? 2 : 1))
                            HStack(spacing: 3) {
                                Text(kind.label(incoming: incoming)).lineLimit(1).minimumScaleFactor(0.82)
                                Spacer(minLength: 0)
                                if existing?.kind == kind {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                                }
                            }
                            .font(.system(size: 11, weight: kind == pick ? .semibold : .regular))
                            .foregroundStyle(kind == pick ? Theme.text : Theme.textDim)
                        }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(kind == pick ? .isSelected : [])
                    .help("单击在主画面预览，确认后点击应用。只改变当前片段的" + side + "。")
                    .onHover { active in
                        if active { hover = kind } else if hover == kind { hover = nil }
                    }
                }
            }
            .padding(.horizontal, 10).padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var controls: some View {
        let enabled = target != nil && available > 0
        let range = 1...max(1, available)
        let binding = Binding<Int>(get: { frameCount }, set: { frames = $0 })
        let top = min(max(2, available), max(1, Int(3 * fps), frameCount))
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Text("时长").foregroundStyle(Theme.textDim)
                Slider(value: Binding(get: { Double(frameCount) }, set: { frames = Int($0.rounded()) }),
                       in: 1...Double(top), step: 1)
                    .controlSize(.small).tint(Theme.accent).frame(minWidth: 26)
                    .disabled(!enabled || available <= 1)
                    .accessibilityLabel(side + "时长")
                Text(String(format: "%.2f s", seconds)).font(Theme.mono(10)).fixedSize().help("\(frameCount) 帧")
                Stepper(side + "时长", value: binding, in: range)
                    .labelsHidden().controlSize(.mini).disabled(!enabled)
            }
            if available < 1 {
                Text("请先缩短另一端的动画或延长片段")
                    .lineLimit(2).foregroundStyle(Theme.textDim)
            } else if let effect = existing {
                let count = Int((effect.duration * fps).rounded())
                let effectName = effect.kind.label(incoming: incoming)
                Text("当前\(side) · \(effectName)  \(count) 帧")
                    .lineLimit(1).foregroundStyle(Theme.textDim)
            } else {
                Text("仅作用于单个片段的" + (incoming ? "开头" : "结尾")).foregroundStyle(Theme.textDim)
            }
            HStack(spacing: 6) {
                Button { setAnimation(.init(kind: pick, duration: seconds)) } label: {
                    Text("应用" + side + " · " + pick.label(incoming: incoming))
                        .font(.system(size: 11.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, minHeight: 26)
                        .foregroundStyle(enabled ? Theme.onText : Theme.textFaint)
                        .background(enabled ? Theme.text : Theme.control, in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain).disabled(!enabled)
                Button { setAnimation(nil) } label: {
                    Image(systemName: "trash").frame(width: 24, height: 26).contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(existing == nil)
                .help("只移除" + side + "动画")
            }
        }
        .font(.system(size: 11)).foregroundStyle(Theme.text)
        .padding(.horizontal, 10).padding(.vertical, 8).background(Theme.raised)
    }

    private func restoreChoice() {
        pick = existing?.kind ?? .fade
        frames = max(1, Int(((existing?.duration ?? 0.5) * fps).rounded()))
    }

    private func setAnimation(_ effect: StudioClipAnimation?) {
        model.studioViewer.clear()
        guard let c = target, effect == nil || available > 0 else { return }
        model.mutate { p in
            guard let i = p.index(of: c.id), let track = p.track(p.clips[i].trackID),
                  !track.locked, !track.hidden else { return }
            if incoming { p.clips[i].animationIn = effect }
            else { p.clips[i].animationOut = effect }
        }
    }
}

private struct StudioAnimationTile: View {
    let kind: StudioClipAnimation.Kind
    let incoming: Bool
    let poster: NSImage?
    let play: Bool
    let duration: Double
    @State private var image: CGImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Request: Equatable {
        let poster: ObjectIdentifier?
        let incoming: Bool
        let animation: Double?
    }

    var body: some View {
        let request = Request(poster: poster.map(ObjectIdentifier.init), incoming: incoming,
                              animation: play && !reduceMotion ? min(3, max(0.55, duration)) : nil)
        RoundedRectangle(cornerRadius: 6).fill(Theme.well).aspectRatio(16 / 9, contentMode: .fit)
            .overlay {
                if let image { Image(decorative: image, scale: 1).resizable() }
            }
            .task(id: request) {
                let cg = poster?.cgImage(forProposedRect: nil, context: nil, hints: nil)
                let renderer = StudioAnimationRenderer.shared
                let start = ProcessInfo.processInfo.systemUptime
                while !Task.isCancelled {
                    var visible = 0.54
                    if let length = request.animation {
                        let elapsed = (ProcessInfo.processInfo.systemUptime - start)
                            .truncatingRemainder(dividingBy: length + 0.45)
                        let progress = max(0, min(1, (elapsed - (incoming ? 0.08 : 0.37)) / length))
                        visible = incoming ? progress : 1 - progress
                    }
                    let result = await renderer.frame(cg, kind, incoming, visible)
                    guard !Task.isCancelled else { return }
                    image = result
                    if request.animation == nil { return }
                    try? await Task.sleep(nanoseconds: 38_000_000)
                }
            }
    }
}

/// The animation is drawn against transparency. When the current clip has a poster,
/// show that actual image, otherwise show a neutral sample graphic.
private actor StudioAnimationRenderer {
    static let shared = StudioAnimationRenderer()
    private let ci = CIContext(options: [.cacheIntermediates: false])
    private let bounds = CGRect(x: 0, y: 0, width: 240, height: 135)
    private lazy var fallback = sample()

    func frame(_ poster: CGImage?, _ kind: StudioClipAnimation.Kind, _ incoming: Bool, _ visible: Double) -> CGImage? {
        guard !Task.isCancelled else { return nil }
        let input: CIImage
        if let poster {
            let ratio = max(bounds.width / CGFloat(poster.width), bounds.height / CGFloat(poster.height))
            let image = CIImage(cgImage: poster).transformed(by: .init(scaleX: ratio, y: ratio))
            input = image.transformed(by: .init(translationX: bounds.midX - image.extent.midX,
                                                 y: bounds.midY - image.extent.midY)).cropped(to: bounds)
        } else { input = fallback }
        let result = StudioAnimations.render(input, kind: kind, incoming: incoming, visible: visible, bounds: bounds)
        return ci.createCGImage(result, from: bounds)
    }

    private func sample() -> CIImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let g = CGContext(data: nil, width: 240, height: 135, bitsPerComponent: 8, bytesPerRow: 0,
                                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return .empty() }
        let dark = CGColor(srgbRed: 0.05, green: 0.12, blue: 0.31, alpha: 1)
        let light = CGColor(srgbRed: 0.15, green: 0.72, blue: 0.84, alpha: 1)
        let gold = CGColor(srgbRed: 1, green: 0.82, blue: 0.5, alpha: 1)
        if let sky = CGGradient(colorsSpace: space, colors: [dark, light] as CFArray, locations: [0,1]) {
            g.drawLinearGradient(sky, start: CGPoint(x: 0, y: 135), end: CGPoint(x: 0, y: 0), options: [])
        }
        g.setFillColor(gold)
        g.fillEllipse(in: CGRect(x: 128, y: 40, width: 66, height: 66))
        g.setFillColor(dark)
        g.move(to: CGPoint(x: 0, y: 28))
        g.addCurve(to: CGPoint(x: 240, y: 58), control1: CGPoint(x: 115, y: 109), control2: CGPoint(x: 114, y: -25))
        g.addLine(to: CGPoint(x: 240, y: 0))
        g.addLine(to: .zero)
        g.fillPath()
        return g.makeImage().map { CIImage(cgImage: $0) } ?? .empty()
    }
}
