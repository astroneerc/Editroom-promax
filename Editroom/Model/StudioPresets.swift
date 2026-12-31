import Foundation

extension RGBA {
    init(studio hex: String) {
        let value = UInt32(hex,radix:16) ?? 0xffffff
        self.init(r:Double(value>>16&255)/255,g:Double(value>>8&255)/255,b:Double(value&255)/255,a:1)
    }
}

/// Palette, glyph treatments and plates are local drawing instructions.
/// Text, placement, tracking and size belong to the title, not to a preset.
struct StudioInk {
    let group: String, title: String
    let fill: RGBA, bottom: RGBA?, edge: RGBA?, accent: RGBA
    let mode: String
    let weight: Double
    let font: String?
    let bold: Bool
    private static let catalogue = """
口播 白字黑边 FFFFFF - 101015 080810 clean 7
口播 黄字黑边 FFE13A - 141015 111010 clean 8
口播 柠檬强调 E1FF56 - 14221F 000000 lift 7
口播 奶油咖啡 FFF4DF - 633424 51200B lift 5
口播 冰蓝描边 FFFFFF - 1C5489 093560 lift 6
口播 红字白边 E72B34 - FFF9F0 441123 lift 8
口播 白色投影 FFFFFF - - 10131D shadow 0
口播 绿字白投影 0D644E - FFFFFF 9AFFD0 lift 5
综艺 爆米花 FFF7A1 FFB632 261537 FF5335 depth 8
综艺 元气橙 FFF7D9 FFDC53 A43117 F76927 depth 7
综艺 草莓软糖 FFFFFF FFB7CD 8A1541 FF4387 depth 7
综艺 搞怪紫 E5FF38 - 411674 A560FF double 7
综艺 机智蓝 FFFFFF 77EEFF 123064 3897FF double 7
综艺 惊叹红 FFFFEB - 231513 FA353D double 9
综艺 青柠撞色 F4FF86 6BFFD0 132438 15AD98 depth 6
综艺 反转黑 1C1824 - FFFFFF FFD439 depth 8
可爱 白桃牛奶 FFF9F2 - E98197 FFCED8 double 6
可爱 奶油饼干 743E31 - FFEECC E8AC67 double 7
可爱 薄荷糖 F8FFFB BDFFDF 168E80 8DE8BB double 6
可爱 葡萄汽水 FFFFFF E0CAFF 7338A6 AB70EE depth 5
可爱 棉花云 4573BA - FFFFFF A2DEFF double 8
可爱 蜜糖小熊 FFE8AF - 593326 D48349 lift 5
可爱 西瓜冰 FF5D75 - FFFBDE 36836A double 7
可爱 蓝莓果冻 FFFFFF 8EB3FF 361577 B7A5FB double 5
渐变 炫彩渐变 FFF268 FF50B5 371960 5E49EA lift 5
渐变 夕照熔金 FFFCDF E89B2C 542509 C8650A shadow 2
渐变 落日珊瑚 FFE2A1 FB546F 5F1123 BC2947 lift 4
渐变 极光紫 79ECFF BE70FF 231B54 665AF8 shadow 3
渐变 海盐蓝 FFFFFF 43CCFF 183F6D 122C44 shadow 3
渐变 银色金属 FFFFFF 7F8C9C 162132 B0B9CA depth 4
渐变 翡翠青 D1FF75 1FD694 12474A 007062 lift 4
渐变 霓彩折光 FF7EB5 84FEFF 250E38 5940A0 shadow 5
霓虹 青色霓虹 E6FEFF - 2DECEB 00E7EA glow 2
霓虹 玫红灯牌 FFF0FB - FD4AAF FF1883 glow 3
霓虹 电玩紫 FEFCFF B890FF 873DFF 7A2CFF glow 2
霓虹 琥珀夜灯 FFFAE5 - FFB22D FF7700 glow 2
霓虹 夜光绿 F0FFE1 - AAFF4F 6BFF00 glow 3
霓虹 高光白 FFFFFF - - FFFFFF glow 0
霓虹 蓝色电弧 E0FAFF - 5394FF 214AFF glow 3
霓虹 暗夜红 FFE5E2 - FE3023 F21E0F glow 2
气泡 黑底白字 FFFFFF - - 11141D pill 0
气泡 粉色背景字幕 65152F - - FFB3C8 pill 0
气泡 贴纸黄 1D1623 - - FFDD41 bubble 0
气泡 白色对话 112036 - - FDFBEE bubble 0
气泡 冰川蓝 12395A - - A8ECFF bubble 0
气泡 紫色心情 FFFFFF - - 6F4DD3 bubble 0
气泡 绿色聊天 082F23 - - 93F4AE bubble 0
气泡 红色提示 FFFFFF - - D92646 pill 0
标签 新闻蓝 FFFFFF - - 1757BC bar 0
标签 快讯白 FFFFFF - - D13429 bar 0
标签 磨砂黑 FFF9DB - - 090A13 plate 0
标签 黑字黄底 14151A - - FBDC42 plate 0
标签 荧光笔 FFFFFF - 162239 FF7852 underline 4
标签 山海青 FFFFFF - - 116E73 bar 0
标签 粉彩涂抹 334251 - FFFFFF FDAFBE underline 3
标签 重点标注 101318 - F7F3E3 D4FF2C underline 3
影视 电影白 FFFEFA - - 000000 shadow 0 SongtiSC-Regular
影视 金色片名 FFE6AA C1843A - 311708 shadow 0 SongtiSC-Bold
影视 红墙 E53222 - - 250408 shadow 0 SongtiSC-Black
影视 水墨黑 1E2022 - F1ECCA 1B1716 shadow 2 STKaitiSC-Regular
影视 青瓷 E0FFEF 73BAB7 - 072D33 shadow 0 SongtiSC-Regular
影视 港片黄 FFE555 - 291813 1D1815 shadow 4 STKaitiSC-Bold
影视 旧时光 DDCFB0 - - 261811 shadow 0 SongtiSC-Regular
影视 星尘银 E8EFF9 92A1B4 - 101529 shadow 0 SongtiSC-Bold
手写 日记白 FFFFFF - - 2D2C31 shadow 0 STKaitiSC-Regular
手写 花笺 FFE7DB - 683935 C57567 lift 3 STKaitiSC-Regular
手写 铅笔蓝 2E5598 - FFFFFF 9ADFFF double 4 STKaitiSC-Bold
手写 朱砂 C23426 - FFF0CD 3D1211 lift 4 STKaitiSC-Bold
手写 糯米 FFF3D1 - 743329 DBA58D double 4 STKaitiSC-Regular
手写 明信片 3D362F - - FFF5DE plate 0 STKaitiSC-Regular
手写 森系笔记 E7FF99 - 234428 122019 shadow 3 STKaitiSC-Regular
手写 桃粉笔 FFFDF8 - EB719C 972B57 lift 4 STKaitiSC-Bold
复古 套色印刷 FFEBC1 - 202631 C73934 offset 3
复古 红蓝错版 FFFFFF - 091423 E82957 split 2
复古 录像绿 C0FFBD - 154928 48A95D offset 4
复古 赛博紫 FF9BDD - 341255 62EBFF split 4
复古 黑胶海报 FFE985 - 361F1B C44A1A depth 6 SongtiSC-Bold
复古 海报蓝 E9F2F3 - 113343 2993CA offset 4
复古 南洋招牌 FFF3C2 - 7C1D1C 058C85 depth 6 STKaitiSC-Bold
复古 奶茶店 6C3626 - FFF3DF DA7A39 offset 6
"""
    static let all: [Self] = catalogue.split(separator:"\n").map { line in
        let f = line.split(separator:" ").map(String.init)
        let font = f.count > 8 ? f[8] : nil
        return StudioInk(group:f[0],title:f[1],fill:RGBA(studio:f[2]),bottom:f[3] == "-" ? nil : RGBA(studio:f[3]),
                         edge:f[4] == "-" ? nil : RGBA(studio:f[4]),accent:RGBA(studio:f[5]),mode:f[6],
                         weight:Double(f[7]) ?? 0,font:font,bold:!(font?.hasSuffix("Regular") ?? false))
    }
    static let index = Dictionary(uniqueKeysWithValues:all.map { ($0.title,$0) })
    var plate: Bool { ["pill","bubble","bar","plate","underline"].contains(mode) }
    func shadow(at pt: Double) -> TextShadow? {
        let glow = mode == "glow"
        guard glow || mode == "shadow" || mode == "lift" else { return nil }
        return TextShadow(color:accent,opacity:glow ? 1.0 : 0.86,blur:pt*(glow ? 0.36 : mode == "lift" ? 0.02 : 0.115),
                          distance:glow ? 0 : pt*(mode == "lift" ? 0.081 : 0.046),angle:mode == "lift" ? 146 : nil)
    }
    func paint(_ style: inout TextStyle) {
        if style.studioInk == nil {
            var base=style; base.string=""; base.studioBase=nil
            style.studioBase=try? JSONEncoder().encode(base)
        }
        style.studioInk=title
        style.fontName=font ?? "PingFang SC"
        style.bold=bold
        style.color=fill
        style.shadow=shadow(at:style.size)
        style.outline=edge.map { TextOutline(color:$0,width:style.size*weight/100) }
    }
    func paint(_ s: inout CaptionStyle) {
        if s.studioInk == nil {
            var before=s; before.studioBase=nil
            s.studioBase=try? JSONEncoder().encode(before)
        }
        s.studioInk=title
        s.fontName=font ?? "PingFang SC"
        s.bold=bold
        s.textColor=fill
        s.outline=edge != nil
        s.outlineColor=edge ?? .black
        s.highlightColor=plate ? fill : (bottom ?? RGBA(studio:"FFD548"))
        s.shadow=shadow(at:s.size)
    }
}

extension TextStyle {
    mutating func removeStudioInk() {
        guard studioInk != nil else { return }
        let original=studioBase.flatMap { try? JSONDecoder().decode(TextStyle.self,from:$0) } ?? TextStyle()
        fontName=original.fontName; bold=original.bold; color=original.color
        shadow=original.shadow; outline=original.outline; studioInk=nil; studioBase=nil
    }
}
extension CaptionStyle {
    mutating func removeStudioInk() {
        guard studioInk != nil else { return }
        let original=studioBase.flatMap { try? JSONDecoder().decode(CaptionStyle.self,from:$0) } ?? CaptionStyle()
        fontName=original.fontName; bold=original.bold; textColor=original.textColor; highlightColor=original.highlightColor
        outline=original.outline; outlineColor=original.outlineColor; shadow=original.shadow; studioInk=nil; studioBase=nil
    }
}

struct StudioSticker {
    let group: String, title: String, mark: String, ink: String?
    static let all: [StudioSticker] = [
        ("标记","指向右:➜:贴纸黄 指向左:⬅:元气橙 向下看:↓:黄字黑边 看这里:↘:柠檬强调 重点圈:◯:红字白边 对勾:✓:薄荷糖 红叉:✕:惊叹红 叹号:!!:爆米花 问号:?!:反转黑 爱心:♥:草莓软糖 星标:★:夕照熔金 闪光:✦:高光白"),
        ("综艺","震惊:啊？:爆米花 无语:···:白色对话 笑场:哈哈哈:元气橙 路过:飘过:绿色聊天 等等:等等！:惊叹红 懵圈:？？？:机智蓝 后来:后来…:日记白 懂了:懂了:薄荷糖 不信:真的假的:冰川蓝 好耶:好耶！:白桃牛奶"),
        ("手账","日期:DAY·01:明信片 记录:REC:红色提示 路线:GO!:柠檬强调 打卡:打卡:粉色背景字幕 正在直播:LIVE:快讯白 新品:NEW:套色印刷 片尾:END:电影白 开始:▶:白字黑边"),
        ("表情","笑哭:😂 吃惊:😱 点赞:👍 鼓掌:👏 无语脸:🙃 墨镜:😎 思考:🤔 委屈:🥺 捂脸:🤦 调皮:😜 猫猫:🐱 柴犬:🐶"),
        ("氛围","火焰:🔥 粒子:✨ 彩带:🎉 烟花:🎆 气球:🎈 雪花:❄️ 咖啡:☕️ 摄影机:🎥 场记板:🎬 话筒:🎤 定位:📍 相机:📷")
    ].flatMap { group,line in
        line.split(separator:" ").map {
            let f=$0.split(separator:":").map(String.init)
            return StudioSticker(group:group,title:f[0],mark:f[1],ink:f.count > 2 ? f[2] : nil)
        }
    }
    func style() -> TextStyle {
        var s=TextStyle()
        s.string=mark; s.size=ink == nil ? 162 : 104
        if let ink { StudioInk.index[ink]?.paint(&s) }
        else { s.fontName="Apple Color Emoji"; s.bold=false }
        return s
    }
}

enum StudioLooks {
    // category, name, exposure in stops, contrast, saturation, temperature,
    // magenta, black lift, shadow and highlight hues in signed RGB / 100.
    private static let table = """
人像 蜜桃 0.15 -5 4 8 8 4 1 0 2 4 1 0
人像 白茶 0.24 -12 -8 3 2 3 0 1 2 3 2 0
人像 杏仁奶 0.14 -7 -14 15 3 6 1 0 -1 4 2 0
人像 窗边 0.05 8 -6 1 2 2 -2 1 4 5 3 -1
人像 晴空 0.16 4 3 -7 2 2 -3 2 6 2 1 1
风景 海岛 0.08 12 21 -7 -3 1 -6 3 5 3 4 0
风景 松林 -0.15 8 1 2 -9 2 -3 4 1 4 2 -3
风景 青山 0.02 -4 -16 -1 -3 6 -6 2 3 3 2 -2
风景 晚霞 0.01 14 19 19 14 1 1 -3 6 10 1 -4
风景 北境 -0.13 7 -20 -18 0 4 -2 1 4 0 2 4
复古胶片 琥珀负片 -0.06 13 -4 14 2 5 -1 2 2 5 0 -4
复古胶片 日光卷 0.12 9 8 10 -2 3 -5 4 7 6 2 -2
复古胶片 过期相纸 -0.1 -6 -25 15 5 14 8 0 -2 1 -2 -7
复古胶片 港风 -0.13 18 15 4 -8 2 -7 0 4 9 1 -6
复古胶片 千禧蓝 0.08 11 6 -12 8 4 1 0 9 0 4 4
影视级 青橙宽银幕 -0.06 17 -9 1 1 2 -9 3 6 10 3 -7
影视级 纪录片 0.0 6 -16 0 0 2 0 0 1 1 1 0
影视级 低调冷光 -0.33 13 -21 -10 6 2 0 -2 7 0 1 4
影视级 沙丘 -0.16 19 -32 19 4 3 2 0 -6 8 3 -4
影视级 红蓝对照 -0.12 23 17 -3 6 0 -5 -5 16 14 -3 -4
夜景 赛博街灯 -0.12 11 26 -10 17 2 4 -6 14 5 -2 2
夜景 蓝调时刻 -0.27 9 -1 -24 3 5 -3 1 8 1 0 5
夜景 夜市 0.18 16 12 16 4 2 -1 -3 4 5 3 -3
夜景 路灯 -0.24 12 -17 7 3 3 -3 -1 4 12 6 -7
夜景 月白 -0.06 -3 -51 -8 0 4 0 0 3 0 1 4
美食 烘焙 0.08 12 11 18 3 2 3 1 0 3 1 -1
美食 青柚 0.17 6 18 -3 -9 2 -5 3 0 2 4 -3
美食 奶油 0.23 -18 -3 12 0 5 2 0 0 1 1 -1
美食 烟火气 -0.07 16 25 13 5 2 4 -2 -4 4 1 -1
美食 冰汽水 0.16 10 22 -11 -1 0 -2 2 6 1 3 3
黑白 银盐 0.08 20 -100 0 0 4 0 0 1 0 0 0
黑白 硬光 -0.2 40 -100 0 0 0 0 0 0 0 0 0
黑白 雾面 0.02 -8 -100 0 0 13 0 0 0 0 0 0
黑白 森山 -0.34 26 -100 0 0 3 0 0 0 0 0 0
黑白 高调白 0.39 10 -100 0 0 1 0 0 0 0 0 0
冬日 初雪 0.23 -7 -23 -11 3 5 0 1 4 1 1 3
冬日 暖炉 0.06 6 7 24 6 2 1 0 2 8 2 -5
冬日 冰河 0.06 20 -30 -20 4 2 -2 1 7 2 4 4
冬日 雪松 -0.09 5 -28 -1 -9 5 -3 4 3 2 4 0
冬日 圣诞灯火 -0.03 16 21 12 9 1 -2 1 2 10 2 -6
"""
    static let all: [(group:String,name:String,recipe:GradeRecipe)] = table.split(separator:"\n").map { line in
        let f=line.split(separator:" ").map(String.init)
        let n=f.dropFirst(2).map { Double($0)! }
        let recipe=GradeRecipe(exposure:n[0],contrast:n[1],saturation:n[2],temperature:n[3],tint:n[4],
                               shadows:(n[6]/100,n[7]/100,n[8]/100),highlights:(n[9]/100,n[10]/100,n[11]/100),fade:n[5]/100)
        return (f[0],f[1],recipe)
    }
}

struct StudioEQ {
    let group: String, title: String, eq: Equalizer
    init(_ group:String,_ title:String,_ eq:Equalizer) { self.group=group;self.title=title;self.eq=eq }
    static let all: [StudioEQ] = [
        .init("人声","清晰人声",.init(-2,1.5,2.5,cutRumble:true)),.init("人声","温暖旁白",.init(2,2,-1.5,cutRumble:true)),
        .init("人声","口播提亮",.init(-3,3,4,cutRumble:true)),.init("人声","柔和齿音",.init(0,1,-4,cutRumble:true)),
        .init("人声","减轻闷响",.init(-6,-1,3,cutRumble:true)),.init("人声","低切去轰鸣",.init(0,0,0,cutRumble:true)),
        .init("场景","电话",.init(-12,4,-12,cutRumble:true)),.init("场景","收音机",.init(-8,5,-5,cutRumble:true)),
        .init("场景","隔墙",.init(3,-5,-12)),.init("场景","水下",.init(5,-8,-11)),
        .init("场景","远处",.init(-5,-1,-7)),.init("场景","老电视",.init(-8,3,-3)),
        .init("混音","配乐避让",.init(1,-4,1.5)),.init("混音","厚实低音",.init(5,0,-1)),
        .init("混音","通透高音",.init(-1,1,4)),.init("混音","大鼓冲击",.init(4,-2,2)),
        .init("混音","现场氛围",.init(2,-2,3)),.init("混音","低频衰减",.init(-7,0,0,cutRumble:true))
    ]
}
