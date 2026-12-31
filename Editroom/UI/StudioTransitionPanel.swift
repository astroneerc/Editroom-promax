import SwiftUI
import CoreImage
import CoreGraphics

/// Target a join between two neighbours. The clip on its right is just the stable key
/// used by the document format. No edit here moves a clip or changes a source trim.
struct StudioTransitionPanel: View {
    @ObservedObject var model: EditorModel
    @State private var query = ""
    @State private var filter = "全部"
    @AppStorage("studio.transition.favourites") private var stars = ""
    @State private var pick: TransitionKind = .dissolve
    @State private var hover: TransitionKind?
    @State private var animatePick = false
    @State private var seconds: Double = 0.5
    @State private var placement: Side?
    @State private var playhead: Double?
    @State private var message = ""
    @State private var batch: Request?
    @FocusState private var editing: Bool

    private enum Side: String, CaseIterable {
        case pinned = "当前接缝", nearest = "最近接缝"
        case left = "左侧接缝", right = "右侧接缝", between = "选中之间"
    }
    private struct Choice {
        var side: Side
        var clips: [Clip]
    }
    private struct Target: Equatable {
        var ids: [UUID]
        var current: Transition?
    }
    private struct Request: Identifiable {
        let id = UUID()
        var ids: Set<UUID>
        var kind: TransitionKind?
        var length: Double
        var scope: String
    }

    private var favourites: Set<String> { Set(stars.split(separator: ",").map(String.init)) }
    private var fps: Double { max(1, model.project.fps) }
    private var length: Double { max(1, (seconds * fps).rounded()) / fps }
    private var frameLength: Binding<Double> {
        Binding(get: { length }, set: { seconds = max(1, ($0 * fps).rounded()) / fps })
    }
    private var matching: [TransitionKind] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let liked = favourites
        return TransitionKind.allCases.filter {
            (filter == "全部" || filter == $0.category || (filter == "收藏" && liked.contains($0.rawValue)))
                && (q.isEmpty || $0.label.localizedCaseInsensitiveContains(q)
                    || $0.rawValue.localizedCaseInsensitiveContains(q) || $0.category.contains(q))
        }
    }

    private var categories: [String] {
        var parsed = [String]()
        for kind in TransitionKind.allCases where !parsed.contains(kind.category) { parsed.append(kind.category) }
        return parsed
    }

    private var choices: [Choice] {
        let p = model.project
        let tracks = p.videoTracks.filter { !$0.hidden && !$0.locked }
        let visible = Set(tracks.map(\.id))
        if let id = model.studioSeamID {
            guard let b = p.clip(id), visible.contains(b.trackID), p.previous(touching: b) != nil else { return [] }
            return [Choice(side: .pinned, clips: [b])]
        }
        let selected = p.clips.filter { visible.contains($0.trackID) && model.selection.contains($0.id) }
        let cursor = playhead ?? model.playhead
        if selected.isEmpty {
            // A locked, hidden or audio-only selection must never silently edit a different track.
            guard model.selection.isEmpty else { return [] }
            let nearest = tracks.compactMap { track -> Clip? in
                let ordered = p.clips.filter { $0.trackID == track.id }.sorted { $0.start < $1.start }
                return zip(ordered, ordered.dropFirst()).lazy
                    .filter { abs($0.end - $1.start) <= 0.5 / p.fps }
                    .map { $0.1 }.min { abs($0.start - cursor) < abs($1.start - cursor) }
            }.min { abs($0.start - cursor) < abs($1.start - cursor) }
            return nearest.map { [Choice(side: .nearest, clips: [$0])] } ?? []
        }

        // Two selected neighbours imply their shared seam, never the external edges.
        let between = selected.filter { b in
            guard let a = p.previous(touching: b) else { return false }
            return model.selection.contains(a.id)
        }
        if !between.isEmpty { return [Choice(side: .between, clips: between)] }
        let left = selected.filter { p.previous(touching: $0) != nil }
        let right = selected.compactMap { p.next(touching: $0) }
        let options = [Choice(side: .left, clips: left), Choice(side: .right, clips: right)]
        return options.filter { !$0.clips.isEmpty }.sorted { a, b in
            abs(a.clips[0].start - cursor) < abs(b.clips[0].start - cursor)
        }
    }

    private func choice(_ options: [Choice]) -> Choice? {
        options.first { $0.side == placement } ?? options.first
    }
    private var targets: [Clip] { choice(choices)?.clips ?? [] }
    private var oneTrack: UUID? {
        let clips = targets
        guard let first = clips.first, clips.allSatisfy({ $0.trackID == first.trackID }) else { return nil }
        return first.trackID
    }
    /// Build the full list only when the user requests a batch, not on each pointer movement.
    private func requestTrack(_ kind: TransitionKind?) {
        guard let trackID = oneTrack else { return }
        let p = model.project
        let items = p.clips.filter { $0.trackID == trackID && (kind != nil || $0.transitionIn != nil)
            && p.previous(touching: $0) != nil }
        guard !items.isEmpty else {
            message = kind == nil ? "这条轨道没有可移除的转场。" : "请先将这条轨道上的镜头首尾相接。"
            return
        }
        request(kind, on: items, whole: true)
    }

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                toolbar
                gallery
                Divider()
                controls(compact: g.size.height < 320)
            }
        }
        .onChange(of: length) { _, newLength in
            if model.studioViewer.source == .transition {
                model.previewTransition(pick, into: targets.first, seconds: newLength)
            }
        }
        .onChange(of: model.selection) { _, _ in placement = nil; message = "" }
        .onChange(of: model.studioSeamID) { _, _ in placement = nil; message = "" }
        .task {
            // The editor's playhead is intentionally not @Published. Follow a parked
            // playhead while leaving a manually picked seam pinned during review.
            while !Task.isCancelled {
                if !model.isPlaying, model.studioSeamID == nil, playhead != model.playhead {
                    playhead = model.playhead
                }
                try? await Task.sleep(nanoseconds: 160_000_000)
            }
        }
        .alert(item: $batch) { op in
            let detail = op.kind.map { "「\($0.label)」将替换已有的转场。转场将横跨每个接缝，余帧不足时用边缘帧补齐。" }
                ?? "将移除这些切点上的转场。"
            return Alert(title: Text("\(op.scope) · \(op.ids.count) 个切点"),
                         message: Text("\(detail)镜头长度保持不变，可用 ⌘Z 一次撤销。"),
                         primaryButton: .default(Text(op.kind == nil ? "移除" : "应用")) { commit(op) },
                         secondaryButton: .cancel(Text("取消")))
        }
    }

    private var toolbar: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.textDim)
                TextField("搜索转场 · \(TransitionKind.allCases.count)", text: $query)
                    .textFieldStyle(.plain).focused($editing)
                    .onExitCommand { query = ""; editing = false }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8).frame(height: 25)
            .background(Theme.field, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(editing ? Theme.accent : Theme.stroke))
            HStack(spacing: 5) {
                filterButton("全部", symbol: "square.grid.2x2")
                filterButton("收藏", symbol: "star.fill")
                Spacer(minLength: 0)
                Menu {
                    ForEach(categories, id: \.self) { group in
                        Button { filter = group } label: {
                            if group == filter { Label(group, systemImage: "checkmark") } else { Text(group) }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(categories.contains(filter) ? filter : "分类")
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                    }
                    .foregroundStyle(categories.contains(filter) ? Theme.accent : Theme.textDim)
                    .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
            .frame(height: 22)
        }
        .font(.system(size: 11, weight: .medium))
        .padding(.horizontal, 10).padding(.vertical, 8)
    }

    private func filterButton(_ title: String, symbol: String) -> some View {
        Button { filter = title } label: {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 9))
                Text(title)
            }
            .lineLimit(1)
            .padding(.horizontal, 6).frame(height: 21)
            .foregroundStyle(filter == title ? Theme.text : Theme.textDim)
            .background(filter == title ? Theme.well : Color.clear, in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(filter == title ? .isSelected : [])
    }

    private var gallery: some View {
        let visible = matching
        return ScrollView {
            if visible.isEmpty {
                Text(query.isEmpty && filter == "收藏" ? "点转场旁的星标加入收藏" : "没有匹配的转场")
                    .multilineTextAlignment(.center).font(.system(size: 11))
                    .foregroundStyle(Theme.textDim).padding(10)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 76, maximum: 144), spacing: 8)], spacing: 8) {
                    ForEach(visible, id: \.self) { kind in tile(kind) }
                }
                .padding(.horizontal, 10).padding(.top, 1).padding(.bottom, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .id(filter + "|" + query)
        .onChange(of: filter) { _, _ in hover = nil; model.studioViewer.clear() }
        .onChange(of: query) { _, _ in hover = nil; model.studioViewer.clear() }
    }

    private func tile(_ kind: TransitionKind) -> some View {
        let selected = kind == pick
        let liked = favourites.contains(kind.rawValue)
        let playing = kind == hover || (hover == nil && selected && animatePick)
        return VStack(spacing: 3) {
            Button {
                editing = false
                if pick != kind && targets.first?.transitionIn == nil { seconds = kind.preferredSeconds }
                pick = kind
                animatePick = true
                message = ""
                model.previewTransition(kind, into: targets.first, seconds: length)
            } label: {
                StudioTransitionThumb(kind: kind, playing: playing, seconds: length)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(selected ? Theme.accent : (kind == hover ? Theme.text : Theme.stroke),
                                      lineWidth: selected ? 2 : 1))
                    .overlay(alignment: .bottomTrailing) {
                        if selected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 8, weight: .black))
                                .foregroundStyle(Color.white).frame(width: 15, height: 15)
                                .background(Theme.accent, in: Circle()).padding(4)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(kind.label)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .help("\(kind.category) · \(kind.label)    单击在主画面预览，点击应用或拖至接缝")
            .onDrag {
                let item = NSItemProvider()
                let payloads = [
                    ("io.github.astroneerc.editroomstudio.transition", kind.rawValue),
                    ("io.github.astroneerc.editroomstudio.transition.seconds", String(selected ? length : kind.preferredSeconds))
                ]
                for (type, value) in payloads {
                    item.registerDataRepresentation(forTypeIdentifier: type, visibility: .all) { done in
                        done(Data(value.utf8), nil)
                        return nil
                    }
                }
                return item
            }
            .onHover { active in
                if active { hover = kind } else if hover == kind { hover = nil }
            }
            .contextMenu {
                Button("应用「\(kind.label)」") { pick = kind; request(kind, on: targets) }.disabled(targets.isEmpty)
                Button(liked ? "取消收藏" : "加入收藏") { toggleStar(kind) }
            }
            HStack(spacing: 2) {
                Text(kind.label).font(.system(size: 11, weight: selected ? .semibold : .regular))
                    .lineLimit(1).minimumScaleFactor(0.82).foregroundStyle(selected ? Theme.text : Theme.textDim)
                Spacer(minLength: 0)
                Button { toggleStar(kind) } label: {
                    Image(systemName: liked ? "star.fill" : "star")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(liked ? Color(hex: 0xEAAF45) : Theme.textDim)
                        .frame(width: 18, height: 18).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(liked ? "取消收藏" : "加入收藏")
                .accessibilityLabel("\(liked ? "取消收藏" : "收藏")\(kind.label)")
            }
        }
    }

    private func toggleStar(_ kind: TransitionKind) {
        var f = favourites
        if f.contains(kind.rawValue) { f.remove(kind.rawValue) } else { f.insert(kind.rawValue) }
        stars = f.sorted().joined(separator: ",")
        if hover == kind { hover = nil }
    }

    @ViewBuilder private func seamLabel(_ options: [Choice], selected option: Choice) -> some View {
        let items = option.clips
        HStack(spacing: 4) {
            if options.count > 1 {
                Menu {
                    ForEach(options.map(\.side), id: \.self) { side in
                        Button(side.rawValue) {
                            placement = side
                            if let clips = options.first(where: { $0.side == side })?.clips, clips.count == 1 {
                                model.seek(to: clips[0].start)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(option.side.rawValue)
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
                    }.foregroundStyle(Theme.accent)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            } else {
                Text(option.side.rawValue).foregroundStyle(Theme.accent)
            }
            Spacer(minLength: 0)
            if items.count == 1, let b = items.first {
                Button {
                    model.studioSelectSeam(into: b.id)
                    model.seek(to: b.start)
                } label: {
                    Text(Timecode.full(b.start, fps: fps)).font(Theme.mono(10)).foregroundStyle(Theme.textDim)
                }
                .buttonStyle(.plain).help("选中并定位到两个镜头的接缝")
            } else {
                Text("\(items.count) 个接缝").foregroundStyle(Theme.textDim)
            }
        }
        if items.count == 1, let b = items.first, let a = model.project.previous(touching: b) {
            StudioSeamNames(project: model.project, from: a, to: b)
        }
    }

    private func controls(compact: Bool) -> some View {
        let options = choices
        let option = choice(options)
        let candidates = option?.clips ?? []
        let any = !candidates.isEmpty
        let track = oneTrack
        let target = Target(ids: candidates.map(\.id), current: candidates.count == 1 ? candidates.first?.transitionIn : nil)
        return VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            if let option {
                seamLabel(options, selected: option)
            } else {
                Text("请把两个镜头放在同一条未锁定的画面轨上，首尾相接。")
                    .font(.system(size: 10.5)).foregroundStyle(Theme.textDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 5) {
                Text("时长").foregroundStyle(Theme.textDim)
                Slider(value: frameLength, in: 1 / fps ... 5)
                    .controlSize(.small).tint(Theme.accent)
                    .accessibilityLabel("转场时长").frame(minWidth: 30)
                Text(String(format: "%.2f s", length)).font(Theme.mono(10)).fixedSize()
                    .help("\(Int((length * fps).rounded())) 帧")
                Stepper("时长", value: frameLength, in: 1 / fps ... 5, step: 1 / fps)
                    .labelsHidden().controlSize(.mini)
            }
            if !message.isEmpty {
                Text(message).font(.system(size: 10.5)).foregroundStyle(Theme.textDim).lineLimit(2).help(message)
            } else if !compact {
                let hint = target.current.map { "当前 · \($0.kind.label)  \(Int(($0.duration * fps).rounded())) 帧" }
                Text(hint ?? "可把转场拖到两个镜头之间")
                    .font(.system(size: 10.5)).foregroundStyle(Theme.textDim).lineLimit(1)
            }
            HStack(spacing: 6) {
                Button { request(pick, on: candidates) } label: {
                    Text("应用 · \(pick.label)").font(.system(size: 11.5, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.84)
                        .frame(maxWidth: .infinity, minHeight: 26)
                        .foregroundStyle(any ? Theme.onText : Theme.textFaint)
                        .background(any ? Theme.text : Theme.control, in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain).disabled(!any)
                Button { request(nil, on: candidates) } label: {
                    Image(systemName: "trash").frame(width: 23, height: 26).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("移除选中切点的转场")
                .disabled(!candidates.contains { $0.transitionIn != nil })
                Menu {
                    Button("应用到整条画面轨…") { requestTrack(pick) }
                    Button("移除整轨转场…") { requestTrack(nil) }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 14)).frame(width: 22, height: 24)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .disabled(track == nil)
                .help(track == nil ? "请先选择同一画面轨上的镜头" : "整轨处理")
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 10).padding(.vertical, compact ? 6 : 10)
        .background(Theme.raised)
        .onChange(of: target, initial: true) { old, new in
            if old.ids != new.ids { message = "" }
            if let existing = new.current {
                if pick != existing.kind { animatePick = false }
                pick = existing.kind
                seconds = max(1 / fps, min(5, existing.duration))
            }
        }
    }

    private func request(_ kind: TransitionKind?, on clips: [Clip], whole: Bool = false) {
        let affected = clips.filter { kind != nil || $0.transitionIn != nil }
        guard !affected.isEmpty else { return }
        let op = Request(ids: Set(affected.map(\.id)), kind: kind, length: length, scope: whole ? "整轨" : "所选接缝")
        if op.ids.count > 1 || whole { batch = op } else { commit(op) }
    }

    private func commit(_ op: Request) {
        model.studioViewer.clear()
        let p = model.project
        var effects: [UUID: Transition] = [:]
        var changed = Set<UUID>()
        var shortened = 0
        for id in op.ids {
            guard var b = p.clip(id), let a = p.previous(touching: b),
                  let track = p.track(b.trackID), !track.locked, !track.hidden else { continue }
            if let kind = op.kind {
                var effect = Transition(kind: kind, duration: op.length)
                b.transitionIn = effect
                guard let span = p.transitionSpan(from: a, into: b) else { continue }
                let frames = floor((span.end - span.start) * p.fps + 1e-6)
                guard frames >= 1 else { continue }
                effect.duration = min(op.length, frames / p.fps)
                if effect.duration < op.length - 1e-6 { shortened += 1 }
                effects[id] = effect
            }
            changed.insert(id)
        }
        guard !changed.isEmpty else { message = "接缝不可用，请检查轨道锁定和片段位置。"; return }
        model.mutate { project in
            for i in project.clips.indices where changed.contains(project.clips[i].id) {
                project.clips[i].transitionIn = effects[project.clips[i].id]
            }
        }
        if changed.count == 1, !op.scope.contains("整轨"), let id = changed.first, model.studioSeamID != id {
            model.studioSelectSeam(into: id)
        }
        let count = op.ids.count - changed.count
        message = op.kind == nil ? "已移除 \(changed.count) 处转场" : "已应用 \(changed.count) 处转场"
        if shortened > 0 { message += " · \(shortened) 处限长" }
        if count > 0 { message += " · 跳过 \(count) 处" }
    }
}

/// Shared A → B receipt in the library and inspector, with both complete names on hover.
struct StudioSeamNames: View {
    let project: Project
    let from: Clip
    let to: Clip

    var body: some View {
        let a = project.name(of: from)
        let b = project.name(of: to)
        return HStack(spacing: 4) {
            Text(a).frame(maxWidth: .infinity, alignment: .trailing)
            Image(systemName: "arrow.right").foregroundStyle(Theme.accent).font(.system(size: 10, weight: .semibold))
            Text(b).frame(maxWidth: .infinity, alignment: .leading)
        }
        .lineLimit(1).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text)
        .help("\(a) → \(b)")
    }
}

private struct StudioTransitionThumb: View {
    let kind: TransitionKind
    let playing: Bool
    let seconds: Double
    @State private var image: CGImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RoundedRectangle(cornerRadius: 6).fill(Theme.well).aspectRatio(16 / 9, contentMode: .fit)
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fill)
                }
            }
            .task(id: "\(kind.rawValue)/\(playing)/\(playing ? seconds : 0)/\(reduceMotion)") {
                if !playing || reduceMotion {
                    let frame = kind == .dipToWhite ? 6 : 10
                    let result = await StudioThumbRenderer.shared.render(kind, at: frame)
                    if !Task.isCancelled { image = result }
                    return
                }
                let began = ProcessInfo.processInfo.systemUptime
                let duration = max(0.65, min(seconds, 2.5))
                var last = -1
                while !Task.isCancelled {
                    let t = (ProcessInfo.processInfo.systemUptime - began)
                        .truncatingRemainder(dividingBy: duration + 0.48)
                    let frame = min(24, max(0, Int(24 * (t - 0.16) / duration)))
                    if last != frame {
                        let result = await StudioThumbRenderer.shared.render(kind, at: frame)
                        if Task.isCancelled { return }
                        image = result
                        last = frame
                    }
                    try? await Task.sleep(nanoseconds: 45_000_000)
                }
            }
    }
}

/// One off-main renderer shared by all tiles. Only the hovered or selected tile animates.
/// Frames are bounded to prevent a scroll through the catalogue from retaining every effect.
actor StudioThumbRenderer {
    static let shared = StudioThumbRenderer()
    private let cache = NSCache<NSString, CGImage>()
    private let ci = CIContext(options: [.cacheIntermediates: false])
    private let bounds = CGRect(x: 0, y: 0, width: 240, height: 135)
    private let a = landscape(dusk: true)
    private let b = landscape(dusk: false)

    init() { cache.totalCostLimit = 22 * 1024 * 1024 }

    func render(_ kind: TransitionKind, at frame: Int) -> CGImage? {
        guard !Task.isCancelled else { return nil }
        let key = "\(kind.rawValue)-\(frame)" as NSString
        if let found = cache.object(forKey: key) { return found }
        let stage = StudioTransitions.preview(kind, from: a, to: b, progress: Double(frame) / 24, bounds: bounds)
        guard let image = ci.createCGImage(stage, from: bounds) else { return nil }
        cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    /// Two tiny original landscapes, ink mountains at sunset and a moonlit lighthouse.
    /// Placing their horizons and light sources apart makes the direction of a wipe easy to see.
    static func landscape(dusk: Bool, scale: Int = 1) -> CIImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let g = CGContext(data: nil, width: 240 * scale, height: 135 * scale, bitsPerComponent: 8,
                                bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return .empty() }
        g.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
            CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                    blue: CGFloat(hex & 255) / 255, alpha: alpha)
        }
        func gradient(_ first: Int, _ second: Int, _ y1: CGFloat, _ y2: CGFloat) {
            if let ramp = CGGradient(colorsSpace: space, colors: [color(first), color(second)] as CFArray,
                                     locations: [0, 1]) {
                g.drawLinearGradient(ramp, start: CGPoint(x: 0, y: y1), end: CGPoint(x: 0, y: y2), options: [])
            }
        }
        func shape(_ points: [(CGFloat, CGFloat)], _ hex: Int, _ alpha: CGFloat = 1) {
            g.setFillColor(color(hex, alpha))
            g.beginPath()
            g.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
            g.closePath()
            g.fillPath()
        }
        func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ hex: Int, _ alpha: CGFloat = 1) {
            g.setFillColor(color(hex, alpha))
            g.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius*2, height: radius*2))
        }
        if dusk {
            gradient(0xFFD697, 0xD84C50, 0, 135)
            dot(63, 87, 36, 0xFFE498, 0.24)
            dot(63, 87, 25, 0xFFF0AC)
            shape([(0,0),(0,73),(19,80),(41,74),(54,56),(86,66),(112,74),(160,49),(221,84),(240,68),(240,0)], 0xCC5842)
            shape([(0,0),(0,54),(29,62),(50,48),(84,36),(130,60),(139,59),(162,79),(194,95),(232,65),(240,69),(240,0)], 0x8B3946)
            gradient(0xAF4B48, 0xEF9861, 0, 41)
            shape([(0,0),(0,79),(24,72),(40,50),(68,40),(88,23),(128,0)], 0x3B2942)
            shape([(90,0),(116,13),(152,19),(210,54),(240,50),(240,0)], 0x221F3E)
            for i in 0..<30 {
                let x = CGFloat(i * 7)
                let y = max(0, 60 - x * 0.46)
                let size = CGFloat(8 + 17 * i % 29)
                shape([(x-8,y-17),(x,y+size),(x+8,y-17)], 0x241E36)
            }
            for i in 0..<3 {
                let x = CGFloat(108 + 14 * i)
                let y = CGFloat(i == 1 ? 99 : 91)
                shape([(x-6,y+2),(x,y+1),(x+6,y+4),(x,y-2)], 0x50263B)
            }
        } else {
            gradient(0x51DFDA, 0x142852, 0, 135)
            for i in 0..<68 { dot(CGFloat(83 * i % 241), CGFloat(61 + i * 39 % 76), 0.8, 0xDCF9FF, 0.68) }
            dot(175, 88, 33, 0xC7F3FE, 0.12)
            dot(175, 88, 22, 0xDBF4E6)
            shape([(0,0),(0,51),(42,61),(80,43),(113,62),(152,40),(162,44),(182,33),(240,62),(240,0)], 0x1A677B)
            gradient(0x103052, 0x4DC5C3, 0, 48)
            for i in 0..<90 {
                let x = CGFloat(77 * i % 239), y = CGFloat(13 * i % 46)
                g.setFillColor(color(0xD5FFF9, abs(x-166) < 20 ? 0.62 : 0.21))
                g.fill(CGRect(x: x, y: y, width: CGFloat(4 + i % 17), height: 1))
            }
            shape([(57,84),(148,61),(148,88)], 0xFFFBCF, 0.28)
            shape([(46,36),(53,82),(63,82),(68,36)], 0xFCE6C6)
            shape([(59,36),(60,82),(63,82),(68,36)], 0x81A8AC)
            shape([(50,62),(64,62),(65,53),(49,53)], 0xE45535)
            shape([(48,78),(67,78),(67,82),(48,82)], 0x132945)
            shape([(51,82),(51,90),(64,90),(64,82)], 0xFFD67D)
            shape([(47,89),(58,99),(68,89)], 0x10253B)
            shape([(0,0),(0,54),(28,49),(45,52),(78,43),(89,27),(121,17),(134,0)], 0x102541)
        }
        guard let cg = g.makeImage() else { return .empty() }
        return CIImage(cgImage: cg)
    }
}
