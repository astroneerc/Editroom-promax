import SwiftUI
import CoreImage

enum StudioBin: String, CaseIterable {
    case effects="特效", ink="花字", stickers="贴纸", looks="滤镜", eq="音频", loop="循环"
    var symbol: String {
        switch self {
        case .effects: "sparkles"
        case .ink: "textformat"
        case .stickers: "face.smiling"
        case .looks: "camera.filters"
        case .eq: "waveform"
        case .loop: "repeat"
        }
    }
    struct Card: Identifiable {
        let group: String, title: String, code: String
        var id: String { code }
        init(_ group:String,_ title:String,_ key:String? = nil) {
            self.group=group;self.title=title;self.code=key ?? title
        }
    }
    static let decks: [Self:[Card]] = [
        .effects: StudioPictureFX.all.map { Card($0.category,$0.title,$0.key) },
        .ink: StudioInk.all.map { Card($0.group,$0.title) },
        .stickers: StudioSticker.all.map { Card($0.group,$0.title) },
        .looks: StudioLooks.all.map { Card($0.group,$0.name) } + BuiltInLook.all.prefix(8).map { Card("经典",$0.name) },
        .eq: StudioEQ.all.map { Card($0.group,$0.title) },
        .loop: StudioLoop.keys.map { Card("循环",$0) }
    ]
    var cards: [Card] { Self.decks[self] ?? [] }
    func accepts(_ c:Clip) -> Bool {
        switch self {
        case .effects: c.isTransformable
        case .ink: c.kind == .text
        case .looks: c.kind == .video || c.kind == .image
        case .eq: c.kind == .audio
        case .loop: c.kind != .audio
        case .stickers: false
        }
    }
    func actual(_ c: Clip) -> [String] {
        switch self {
        case .effects: return c.studioPasses?.map(\.key) ?? []
        case .ink: return [c.text.studioInk].compactMap { $0 }
        case .looks: return [c.grade?.look].compactMap { $0 }
        case .eq: return StudioEQ.all.filter { $0.eq == c.eq }.map(\.title)
        case .loop: return [c.studioLoop?.key].compactMap { $0 }
        case .stickers: return []
        }
    }

    func set(_ code: String, to c: inout Clip, value: Double, remove: Bool) {
        guard accepts(c) else { return }
        switch self {
        case .effects:
            var passes=c.studioPasses ?? []
            if remove { passes.removeAll { $0.key == code } }
            else if let i=passes.firstIndex(where: { $0.key == code }) {
                passes[i].amount=value; passes[i].on=true
            } else { passes.append(StudioPass(key:code,amount:value)) }
            c.studioPasses=passes.isEmpty ? nil : passes
        case .looks:
            var grade=c.grade ?? ColorGrade()
            grade.look=remove ? nil : code
            grade.lookIsLog=nil
            grade.lookIntensity=remove ? 1 : value/100
            if !remove { grade.off=false }
            c.grade=grade.isNeutral ? nil : grade
        case .ink:
            if remove { c.text.removeStudioInk() } else { StudioInk.index[code]?.paint(&c.text) }
        case .eq: c.eq=remove ? nil : StudioEQ.all.first { $0.title == code }?.eq
        case .loop: c.studioLoop=remove ? nil : StudioLoop(key:code,period:value)
        case .stickers: break
        }
    }
}

extension EditorModel {
    func studioTargets(_ bin: StudioBin) -> [Clip] {
        project.clips.filter { clip in
            guard selection.contains(clip.id), bin.accepts(clip), let tr=project.track(clip.trackID) else { return false }
            return !tr.locked && !tr.hidden && clip.studioHidden != true
        }
    }
    var studioCaptionInk: Bool {
        selection.isEmpty && project.captions != nil && (captionsFocused || !captionSelection.isEmpty)
    }
    func studioInsert(_ style: TextStyle, duration: Double) {
        let t=project.snapFrame(playhead)
        let chosen=project.videoTracks.last { track in
            !track.locked && !track.hidden && !project.clips.contains { $0.trackID==track.id && $0.start<t+duration && $0.end>t }
        }
        let highest = project.videoTracks.last { track in
            !track.hidden && project.clips.contains { $0.trackID==track.id && $0.start<t+duration && $0.end>t }
        }
        var track=chosen?.id ?? TrackToken.newVideo
        if let highest, let i=project.videoTracks.firstIndex(where: { $0.id == highest.id }),
           let j=project.videoTracks.firstIndex(where:{ $0.id == track }), j<=i { track=TrackToken.newVideo }
        var c=Clip(trackID:track,kind:.text,start:t,duration:duration)
        c.text=style
        insert([c])
    }
    func studioUse(_ bin:StudioBin, code:String, value:Double, remove:Bool=false, add:Bool=false, text:String="") {
        guard bin.cards.contains(where: { $0.code==code }) else { return }
        if bin == .stickers, let sticker=StudioSticker.all.first(where:{ $0.title==code }) {
            if !remove { studioInsert(sticker.style(),duration:2) }
            return
        }
        if bin == .ink && add, let ink=StudioInk.index[code] {
            studioInsert(studioTitle(ink, text: text), duration: 3)
            return
        }
        if bin == .ink && studioCaptionInk {
            setCaptionStyle { style in
                if remove { style.removeStudioInk() } else { StudioInk.index[code]?.paint(&style) }
            }
            return
        }
        let ids=Set(studioTargets(bin).map(\.id))
        guard !ids.isEmpty else { return }
        mutate { p in
            for i in p.clips.indices where ids.contains(p.clips[i].id) {
                bin.set(code,to:&p.clips[i],value:value,remove:remove)
            }
        }
    }
}

struct StudioPresetPanel: View {
    typealias Card=StudioBin.Card
    @ObservedObject var model: EditorModel
    let bin: StudioBin
    @State private var query=""
    @State private var group="全部"
    @State private var pick=""
    @State private var hover=""
    @State private var title=""
    @State private var strength=85.0
    @State private var period=1.6
    @AppStorage("studio.preset.stars") private var favorites=""
    @AppStorage("studio.preset.recent") private var history=""
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var stars: [String] { favorites.components(separatedBy:"|").filter { !$0.isEmpty } }
    private var recent: [String] { history.components(separatedBy:"|").filter { !$0.isEmpty } }
    private func uid(_ card:Card) -> String { bin.rawValue+"."+card.id }
    private func star(_ card:Card) {
        var values=stars
        let name=uid(card)
        if values.contains(name) { values.removeAll { $0==name } } else { values.append(name) }
        favorites=values.joined(separator:"|")
    }
    private var targets:[Clip] { model.studioTargets(bin) }
    private var isCaption:Bool { bin == .ink && model.studioCaptionInk }
    private var applied: Set<String> {
        if isCaption { return Set([model.project.captions?.style.studioInk].compactMap { $0 }) }
        return Set(targets.flatMap { bin.actual($0) })
    }
    private var groups:[String] {
        var names=["全部","收藏","最近"]
        for c in bin.cards where !names.contains(c.group) { names.append(c.group) }
        return names
    }
    private var shown:[Card] {
        let search=query.trimmingCharacters(in:.whitespacesAndNewlines)
        let fav=Set(stars), rec=recent
        let cards=bin.cards.filter { card in
            guard search.isEmpty || (card.title+card.group+card.code).localizedCaseInsensitiveContains(search) else { return false }
            return group=="全部" || group==card.group || (group=="收藏" && fav.contains(uid(card))) || (group=="最近" && rec.contains(uid(card)))
        }
        if group=="最近" { return cards.sorted { (rec.firstIndex(of:uid($0)) ?? 99)<(rec.firstIndex(of:uid($1)) ?? 99) } }
        return cards
    }
    private var value:Double { bin == .loop ? period : strength }
    private var addNew:Bool { bin == .stickers || (bin == .ink && !isCaption && targets.isEmpty) }
    private var canUse:Bool { addNew || isCaption || !targets.isEmpty }
    private var prompt:String {
        if isCaption { return "应用到整条自动字幕轨" }
        if addNew { return "在播放头处添加可编辑" + bin.rawValue }
        if targets.isEmpty {
            switch bin {
            case .eq: return "请选择未锁定的音频片段"
            case .looks: return "请选择视频或图片"
            default: return "请选择未锁定的画面片段"
            }
        }
        return targets.count==1 ? model.project.name(of:targets[0]) : "已选 \(targets.count) 个片段"
    }
    private func apply(_ card:Card, remove:Bool=false, new:Bool=false) {
        model.studioViewer.clear()
        model.studioUse(bin,code:card.code,value:value,remove:remove,add:new || addNew,text:title)
        if !remove { history=([uid(card)]+recent.filter { $0 != uid(card) }.prefix(39)).joined(separator:"|") }
    }
    private func select(_ card: Card) {
        pick = card.code
        if bin == .effects {
            strength = targets.first?.studioPasses?.first(where: { $0.key == card.code })?.amount ?? 85
        }
        model.previewPreset(bin, card: card, value: value, text: title)
    }
    private func refreshPreview() {
        guard model.studioViewer.source == .preset(bin),
              let card = bin.cards.first(where: { $0.code == pick }) else { return }
        model.previewPreset(bin, card: card, value: value, text: title)
    }
    private func restore() {
        let code=targets.first.flatMap { bin.actual($0).last } ?? (isCaption ? model.project.captions?.style.studioInk : nil)
        pick=code ?? ""
        if let t=targets.first {
            if bin == .effects { strength=t.studioPasses?.last?.amount ?? 85 }
            if bin == .looks { strength=(t.grade?.lookIntensity ?? 0.85)*100 }
            period=t.studioLoop?.period ?? 1.6
        }
    }
    var body:some View {
        let cards=shown, enabled=applied
        let current=cards.first { $0.id == pick } ?? cards.first
        let poster=targets.first?.assetID.flatMap { model.media.posters[$0] }
        VStack(spacing:0) {
            HStack(spacing:5) {
                Image(systemName:"magnifyingglass")
                TextField("搜索"+bin.rawValue,text:$query).textFieldStyle(.plain)
                if !query.isEmpty { Button { query="" } label: { Image(systemName:"xmark.circle.fill") }.buttonStyle(.plain) }
                Picker("分类",selection:$group) { ForEach(groups,id:\.self) { Text($0).tag($0) } }
                    .labelsHidden().controlSize(.small).frame(maxWidth:86)
            }
            .padding(.horizontal,9).frame(height:34)
            HStack {
                Text(prompt).lineLimit(1).truncationMode(.middle)
                Spacer(minLength:3)
                Text("\(cards.count) 款").monospacedDigit()
            }.foregroundStyle(Theme.textDim).padding(.horizontal,10).padding(.bottom,7)
            ScrollView {
                LazyVGrid(columns:[GridItem(.adaptive(minimum:78,maximum:148),spacing:8)],spacing:9) {
                    ForEach(cards) { card in
                        tile(card,selected:current?.id==card.id,used:enabled.contains(card.code),poster:poster)
                    }
                }.padding(.horizontal,9).padding(.bottom,10)
                if cards.isEmpty {
                    Text(group=="收藏" ? "点卡片右上角的星标收藏" : "暂无匹配项")
                        .foregroundStyle(Theme.textDim).padding(.top,20)
                }
            }.id(group+query)
            Divider()
            if let card=current { controls(card,canRemove:bin == .effects ? enabled.contains(card.code) : !enabled.isEmpty) }
        }.foregroundStyle(Theme.text).font(.system(size:11))
        .onChange(of:model.selection,initial:true) { _,_ in restore() }
        .onChange(of:isCaption) { _,_ in restore() }
        .onChange(of: value) { _,_ in refreshPreview() }
        .onChange(of: title) { _,_ in refreshPreview() }
        .onChange(of: group) { _,_ in model.studioViewer.clear() }
        .onChange(of: query) { _,_ in model.studioViewer.clear() }
    }
    private func tile(_ card:Card,selected:Bool,used:Bool,poster:NSImage?) -> some View {
        let starred=stars.contains(uid(card))
        return VStack(alignment:.leading,spacing:4) {
            StudioPresetTile(bin:bin,card:card,poster:poster,play:!reduced && hover==card.code,
                             amount:selected ? value : (bin == .loop ? 1.6 : 85),sample:title)
                .clipShape(RoundedRectangle(cornerRadius:6))
                .overlay(RoundedRectangle(cornerRadius:6).strokeBorder(selected ? Theme.accent : Theme.stroke,lineWidth:selected ? 2 : 1))
                .overlay(alignment:.topTrailing) {
                    Button { star(card) } label: {
                        Image(systemName:starred ? "star.fill" : "star").font(.system(size:9))
                            .foregroundStyle(starred ? Color.yellow : .white)
                            .frame(width:19,height:19).background(.black.opacity(0.53),in:Circle())
                    }.buttonStyle(.plain).padding(3).help(starred ? "取消收藏" : "收藏")
                }
            HStack(spacing:3) {
                Text(card.title).lineLimit(1).minimumScaleFactor(0.82)
                Spacer(minLength:1)
                if used { Image(systemName:"checkmark.circle.fill").foregroundStyle(Theme.accent) }
            }.foregroundStyle(selected ? Theme.text : Theme.textDim)
        }.contentShape(Rectangle())
        .onTapGesture(count: 2) {
            pick = card.code
            if canUse { apply(card) }
            else { select(card) }
        }
        .onTapGesture { select(card) }
        .onHover { value in if value { hover=card.code } else if hover==card.code { hover="" } }
        .accessibilityLabel(card.title).accessibilityAddTraits(.isButton)
        .accessibilityAction { select(card) }
        .help(card.group+" · "+card.title+(bin == .eq ? "  双击应用" : "  单击在主画面预览，双击应用"))
    }
    private func controls(_ card:Card,canRemove:Bool) -> some View {
        VStack(spacing:7) {
            if bin == .ink && addNew {
                TextField("输入文字",text:$title).textFieldStyle(.roundedBorder).controlSize(.small)
            }
            if bin == .looks || bin == .effects || bin == .loop {
                HStack(spacing:5) {
                    Text(bin == .loop ? "周期" : "强度")
                    if bin == .loop { Slider(value:$period,in:0.25...8,step:0.05).controlSize(.mini) }
                    else { Slider(value:$strength,in:0...100,step:1).controlSize(.mini) }
                    Text(bin == .loop ? String(format:"%.2fs",period) : "\(Int(strength))%").monospacedDigit()
                }.tint(Theme.accent)
            }
            HStack(spacing:6) {
                Button { apply(card) } label: {
                    Text((addNew ? "添加" : "应用")+" · "+card.title).fontWeight(.semibold).lineLimit(1).minimumScaleFactor(0.76)
                        .frame(maxWidth:.infinity,minHeight:27).foregroundStyle(canUse ? Theme.onText : Theme.textDim)
                        .background(canUse ? Theme.text : Theme.control,in:RoundedRectangle(cornerRadius:6))
                }.buttonStyle(.plain).disabled(!canUse)
                if bin == .ink && !addNew {
                    Button { apply(card,new:true) } label: { Image(systemName:"plus.square").frame(width:19,height:24) }
                        .buttonStyle(.plain).help("另加一个花字片段")
                }
                if !addNew {
                    Button { apply(card,remove:true) } label: { Image(systemName:"trash").frame(width:22,height:24) }
                        .buttonStyle(.plain).disabled(!canRemove).help(bin == .effects ? "移除此特效" : "移除"+bin.rawValue)
                }
            }
        }.padding(9).background(Theme.raised)
    }
}

private struct StudioPresetTile: View {
    let bin:StudioBin, card:StudioBin.Card, poster:NSImage?, play:Bool, amount:Double, sample:String
    @State private var frame:CGImage?
    private struct Request: Equatable {
        let key:String, picture:ObjectIdentifier?, active:Bool, level:Double, sample:String
    }
    var body: some View {
        let motion=bin == .loop || (bin == .effects && StudioPictureFX.index[card.code]?.moving == true)
        let request=Request(key:card.id,picture:poster.map(ObjectIdentifier.init),active:play && motion,level:amount,
                            sample:bin == .ink ? String(sample.prefix(4)) : "")
        RoundedRectangle(cornerRadius:6).fill(Theme.well).aspectRatio(1.77,contentMode:.fit)
            .overlay {
                if bin == .eq, let eq=StudioEQ.all.first(where: { $0.title==card.code })?.eq {
                    HStack(alignment:.center,spacing:3) {
                        ForEach(0..<17,id:\.self) { n in
                            let mix=Double(n%8)/8
                            let db=n < 8 ? eq.bass*(1-mix)+eq.mid*mix : eq.mid*(1-mix)+eq.treble*mix
                            Capsule().fill(Theme.accent.opacity(0.45+0.45*abs(sin(Double(n)*8))))
                                .frame(width:2.5,height:CGFloat(max(3,17+db*1.16)))
                        }
                    }
                } else if let frame {
                    Image(decorative:frame,scale:1).resizable()
                }
            }
            .task(id:request) {
                if bin == .eq { return }
                let renderer=StudioPreview.shared
                var title:CIImage?
                if bin == .ink, let ink=StudioInk.index[card.code] {
                    var s=TextStyle()
                    s.string=request.sample.isEmpty ? "花字" : request.sample
                    s.size=s.string.count>3 ? 328 : 438
                    ink.paint(&s)
                    title=TextRenderer.image(s,renderSize:StudioPreview.size)
                } else if bin == .stickers, let sticker=StudioSticker.all.first(where:{ $0.title==card.code }) {
                    var s=sticker.style()
                    let size=s.string.count>3 ? 320.0 : (s.string.count==1 ? 566.0 : 394.0)
                    s.size=size
                    if let id=sticker.ink { StudioInk.index[id]?.paint(&s) }
                    title=TextRenderer.image(s,renderSize:StudioPreview.size)
                }
                var grade=ColorGrade()
                grade.look=card.code;grade.lookIntensity=amount/100
                let cube=bin == .looks ? GradeBaker.cube(for:grade) : nil
                let cg=poster?.cgImage(forProposedRect:nil,context:nil,hints:nil)
                let start=ProcessInfo.processInfo.systemUptime
                while !Task.isCancelled {
                    let t=request.active ? ProcessInfo.processInfo.systemUptime-start : 0.413
                    let result=await renderer.render(cg,title:title,cube:cube,bin:bin,key:card.code,level:amount,t:t)
                    guard !Task.isCancelled else { return }
                    frame=result
                    if !request.active { return }
                    try? await Task.sleep(nanoseconds:48_000_000)
                }
            }
    }
}

private actor StudioPreview {
    static let shared=StudioPreview()
    static let size=CGSize(width:288,height:162)
    let rect=CGRect(origin:.zero,size:size)
    let ctx=CIContext(options:[.cacheIntermediates:false,.workingColorSpace:NSNull()])
    lazy var sample:CIImage={
        let sky=CIFilter(name:"CILinearGradient",parameters:["inputPoint0":CIVector(x:80,y:135),"inputPoint1":CIVector(x:88,y:54),
            "inputColor0":CIColor(red:0.15,green:0.33,blue:0.56),"inputColor1":CIColor(red:1,green:0.66,blue:0.38)])!.outputImage!.cropped(to:rect)
        let sun=CIFilter(name:"CIRadialGradient",parameters:["inputCenter":CIVector(x:174,y:79),"inputRadius0":34,"inputRadius1":35,
            "inputColor0":CIColor(red:1,green:0.96,blue:0.73),"inputColor1":CIColor.clear])!.outputImage!.cropped(to:rect)
        var img=sun.composited(over:sky)
        for i in 0...2 {
            let color=CIColor(red:0.18-Double(i)*0.06,green:0.36-Double(i)*0.102,blue:0.49-Double(i)*0.097)
            let slope=CIImage(color:color).cropped(to:CGRect(x:-180,y:-260,width:580,height:350-i*28))
            img=slope.transformed(by:.init(rotationAngle:i==1 ? 0.125 : -0.22)).composited(over:img)
        }
        return img.cropped(to:rect)
    }()
    func render(_ poster:CGImage?,title:CIImage?,cube:Data?,bin:StudioBin,key:String,level:Double,t:Double) -> CGImage? {
        guard !Task.isCancelled else { return nil }
        var src=sample
        if let title { src=title }
        else if let poster {
            let scale=max(rect.width/CGFloat(poster.width),rect.height/CGFloat(poster.height))
            let image=CIImage(cgImage:poster).transformed(by:.init(scaleX:scale,y:scale))
            src=image.transformed(by:.init(translationX:rect.midX-image.extent.midX,y:rect.midY-image.extent.midY)).cropped(to:rect)
        }
        if bin == .effects { src=StudioPictureFX.render(key,src,amount:level/100,time:t) }
        if bin == .loop { src=StudioLoop(key:key,period:level).apply(src,at:t,bounds:rect,title:false) }
        if let cube {
            src=src.applyingFilter("CIColorCube",parameters:["inputCubeDimension":GradeCube.dimension,"inputCubeData":cube])
        }
        return ctx.createCGImage(src,from:rect)
    }
}

struct StudioStackPanel: View {
    @ObservedObject var model: EditorModel
    let clip: Clip
    private func update(_ key:String,live:Bool=false,body:@escaping (inout [StudioPass],Int)->Void) {
        let change: (inout Project)->Void = { project in
            guard let i=project.index(of:clip.id),let track=project.track(clip.trackID),!track.locked,!track.hidden,
                  var passes=project.clips[i].studioPasses, let pos=passes.firstIndex(where: { $0.key==key }) else { return }
            body(&passes,pos)
            project.clips[i].studioPasses=passes.isEmpty ? nil : passes
        }
        if live { model.live(autoCommit:false,change) } else { model.mutate(change) }
    }
    private func slider(_ title:String, _ pass:StudioPass, _ path:WritableKeyPath<StudioPass,Double>,
                        _ range:ClosedRange<Double>, _ scale:Double=1, _ unit:String="%") -> some View {
        let value=Binding<Double>(get:{ min(range.upperBound,max(range.lowerBound,pass[keyPath:path]*scale)) },set:{ x in
            update(pass.key,live:true) { list,i in list[i][keyPath:path]=x/scale }
        })
        return HStack {
            Text(title).foregroundStyle(Theme.textDim).frame(width:52,alignment:.leading)
            Slider(value:value,in:range,step:scale == 1 && unit=="%" ? 1 : 0.05,onEditingChanged:{ if !$0 { model.commitLive() } })
                .tint(Theme.accent).controlSize(.mini)
            Text(String(format:unit=="%" ? "%.0f" : "%.2f",value.wrappedValue)+unit).monospacedDigit().frame(width:46,alignment:.trailing)
        }
    }
    private func row(_ pass:StudioPass,position:Int,total:Int) -> some View {
        VStack(spacing:8) {
            HStack(spacing:9) {
                Button { update(pass.key) { list,i in list[i].on.toggle() } } label: { Image(systemName:pass.on ? "eye" : "eye.slash") }
                Text(pass.entry?.title ?? pass.key).fontWeight(.semibold)
                Spacer()
                Button { update(pass.key) { list,i in if i>0 { list.swapAt(i,i-1) } } } label: { Image(systemName:"arrow.up") }.disabled(position==0)
                Button { update(pass.key) { list,i in if i+1<list.count { list.swapAt(i,i+1) } } } label: { Image(systemName:"arrow.down") }.disabled(position==total-1)
                Button { update(pass.key) { list,i in list.remove(at:i) } } label: { Image(systemName:"trash") }.help("移除特效")
            }.buttonStyle(.plain)
            slider(pass.fromAmount == nil ? "强度" : "结束强度",pass,\.amount,0...100)
            if pass.entry?.moving == true { slider("速度",pass,\.speed,0.1...4,1,"×") }
            DisclosureGroup("作用时间与强度变化") {
                VStack(spacing:7) {
                    slider("起点",pass,\.start,0...max(0.01,pass.end*100-1),100)
                    slider("终点",pass,\.end,min(99.99,pass.start*100+1)...100,100)
                    Toggle("起止强度不同",isOn:Binding(get:{ pass.fromAmount != nil },set:{ flag in
                        update(pass.key) { list,i in list[i].fromAmount=flag ? 0 : nil }
                    })).controlSize(.small).frame(maxWidth:.infinity,alignment:.leading)
                    if let amount=pass.fromAmount {
                        HStack {
                            Text("起始强度")
                            Slider(value:Binding(get:{ amount },set:{ v in update(pass.key,live:true){ list,i in list[i].fromAmount=v } }),
                                   in:0...100,step:1,onEditingChanged:{ if !$0 { model.commitLive() } }).controlSize(.mini)
                            Text("\(Int(amount))%")
                        }
                    }
                }.padding(.top,4)
            }.foregroundStyle(Theme.textDim)
        }.padding(10).background(Theme.raised,in:RoundedRectangle(cornerRadius:8))
    }
    var body:some View {
        let list=clip.studioPasses ?? []
        VStack(alignment:.leading,spacing:7) {
            Text("画面特效 · \(list.count)").fontWeight(.semibold)
            ForEach(Array(list.enumerated()),id:\.offset) { index, pass in row(pass,position:index,total:list.count) }
        }.font(.system(size:11.5)).foregroundStyle(Theme.text)
    }
}
