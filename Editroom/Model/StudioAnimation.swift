import CoreImage
import Foundation

/// An effect entirely within a single clip. The two ends can be edited independently.
/// It never changes the edit point, consumes media handles, or moves sound.
struct StudioClipAnimation: Codable, Hashable {
    enum Kind: String, Codable, CaseIterable {
        case fade, zoomIn, zoomOut, focus, rise, spring, slideLeft, slideRight, slideUp, slideDown, tilt, shutter
        case openX, sweep, backSweep, spinLeft, spinRight, drop, pop, hop, roll, diagonal, squash, stretch, flash, mosaic, fold, fling

        func label(incoming: Bool) -> String {
            switch self {
            case .fade: incoming ? "淡入" : "淡出"
            case .zoomIn: incoming ? "放大进入" : "放大消失"
            case .zoomOut: incoming ? "缩小进入" : "缩小消失"
            case .focus: incoming ? "虚焦渐清" : "渐隐失焦"
            case .rise: incoming ? "浮现" : "下沉"
            case .spring: incoming ? "弹入" : "弹出"
            case .slideLeft: "向左滑动"
            case .slideRight: "向右滑动"
            case .slideUp: "向上滑动"
            case .slideDown: "向下滑动"
            case .tilt: incoming ? "旋入" : "旋出"
            case .shutter: incoming ? "上下展开" : "上下合拢"
            case .openX: incoming ? "左右展开" : "左右合拢"
            case .sweep: incoming ? "向右擦入" : "向左擦出"
            case .backSweep: incoming ? "向左擦入" : "向右擦出"
            case .spinLeft: "逆时针旋转"
            case .spinRight: "顺时针旋转"
            case .drop: incoming ? "下落回弹" : "上抛"
            case .pop: "砰然放大"
            case .hop: "蹦跳"
            case .roll: "滚动"
            case .diagonal: "斜向飞移"
            case .squash: "横向弹性"
            case .stretch: "纵向弹性"
            case .flash: "曝光"
            case .mosaic: "像素化"
            case .fold: "折叠"
            case .fling: "甩动"
            }
        }
    }

    var kind: Kind
    var duration: Double
}

enum StudioAnimations {
    /// A later trim may make a clip shorter than its two animations combined.
    /// Keep their relative duration, with a neutral frame where they meet.
    static func durations(_ clip: Clip) -> (head: Double, tail: Double) {
        let head = max(0, clip.animationIn?.duration ?? 0)
        let tail = max(0, clip.animationOut?.duration ?? 0)
        let total = head + tail
        let scale = total > clip.duration && total > 0 ? max(0, clip.duration) / total : 1
        return (head * scale, tail * scale)
    }

    static func apply(_ image: CIImage, clip: Clip, at t: Double, bounds: CGRect) -> CIImage {
        let image = clip.studioLoop?.apply(image, at: t-clip.start, bounds: bounds, title:clip.kind == .text) ?? image
        let span = durations(clip)
        if let effect = clip.animationIn, span.head > 0, t < clip.start + span.head {
            return render(image, kind: effect.kind, incoming: true, visible: (t - clip.start) / span.head, bounds: bounds)
        }
        if let effect = clip.animationOut, span.tail > 0, t > clip.end - span.tail {
            return render(image, kind: effect.kind, incoming: false, visible: (clip.end - t) / span.tail, bounds: bounds)
        }
        return image
    }

    /// Used by both the live compositor and the library's hover previews.
    /// The background remains transparent for titles, overlays and masked images.
    static func render(_ image: CIImage, kind: StudioClipAnimation.Kind, incoming: Bool,
                       visible: Double, bounds: CGRect) -> CIImage {
        guard visible < 1 else { return image }
        guard visible > 0, !bounds.isEmpty else { return CIImage(color: .clear).cropped(to: bounds) }
        let p = CGFloat(visible)
        let eased = p * p * (3 - 2 * p)
        let remaining = 1 - eased
        let travel = (incoming ? -1.0 : 1.0) * remaining
        var opacity = eased
        var scale: CGFloat = 1
        var angle: CGFloat = 0
        var dx: CGFloat = 0, dy: CGFloat = 0
        var sx=1.0, sy=1.0
        var frame = image
        switch kind {
        case .fade: break
        case .zoomIn: scale = 1 + 0.34 * travel
        case .zoomOut: scale = 1 - 0.34 * travel
        case .focus:
            let radius = remaining * min(bounds.width, bounds.height) * 0.023
            frame = frame.cropped(to: bounds).clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius]).cropped(to: bounds)
        case .rise: dy = -0.13 * remaining * bounds.height
        case .spring:
            // Back-ease with a small overshoot, reversed on exit.
            let q = p - 1
            scale = 1 + 0.82 * q * q * (2.45 * q + 1.45)
            opacity = min(1, p * 3)
        case .slideLeft: dx = -travel * bounds.width; opacity = 1
        case .slideRight: dx = travel * bounds.width; opacity = 1
        case .slideUp: dy = travel * bounds.height; opacity = 1
        case .slideDown: dy = -travel * bounds.height; opacity = 1
        case .tilt: angle = travel * 0.33; scale = 1 - 0.35 * remaining
        case .openX:
            frame=frame.cropped(to:bounds.insetBy(dx:remaining*bounds.width/2,dy:0));opacity=1
        case .sweep,.backSweep:
            let left = kind == .sweep ? bounds.minX : bounds.maxX - bounds.width*eased
            frame=frame.cropped(to:CGRect(x:left,y:bounds.minY,width:bounds.width*eased,height:bounds.height));opacity=1
        case .spinLeft,.spinRight: angle=(kind == .spinLeft ? 1 : -1)*travel*4.8; scale=0.2+eased*0.8
        case .drop: dy=pow(1-p,2)*abs(cos(p*6.1))*bounds.height; opacity=min(1,p*4)
        case .pop: scale=1+remaining*1.9; opacity=min(1,p*2)
        case .hop: dy=bounds.height*0.22*sin(3*p*Double.pi)*remaining
        case .roll: dx=travel*bounds.width;angle = -travel*6.28;opacity=1
        case .diagonal: dx=travel*bounds.width;dy=travel*bounds.height
        case .squash: sx=max(0.01,1-pow(1-p,2)*cos(p*8));sy=1+remaining*0.16
        case .stretch: sy=max(0.01,1-pow(1-p,2)*cos(p*8));sx=1+remaining*0.16
        case .flash: frame=frame.applyingFilter("CIExposureAdjust",parameters:["inputEV":4*remaining])
        case .mosaic: frame=frame.applyingFilter("CIPixellate",parameters:["inputScale":max(1,0.12*remaining*bounds.height)]).cropped(to:bounds)
        case .fold: sy=max(0.001,eased);dy=bounds.height*remaining/2
        case .fling: dx=travel*bounds.width*0.55;angle=0.27*travel;dy = -remaining*bounds.height*0.12
        case .shutter:
            let crop = bounds.insetBy(dx: 0, dy: remaining * bounds.height / 2)
            frame = frame.cropped(to: crop)
            opacity = 1
        }
        if dx != 0 || dy != 0 || scale != 1 || angle != 0 || sx != 1 || sy != 1 {
            let matrix = CGAffineTransform(translationX: bounds.midX + dx, y: bounds.midY + dy)
                .rotated(by: angle).scaledBy(x: scale*sx, y: scale*sy)
                .translatedBy(x: -bounds.midX, y: -bounds.midY)
            frame = frame.cropped(to: bounds).transformed(by: matrix)
        }
        if opacity < 1 {
            frame = frame.applyingFilter("CIColorMatrix", parameters: [
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: opacity)
            ])
        }
        return frame.cropped(to: bounds)
    }
}

struct StudioLoop: Codable, Hashable {
    var key: String
    var period: Double
    static let keys = ["呼吸","悬浮","左右摇摆","钟摆","蹦跳","旋转","闪烁","轻震","波浪","律动","心动","绕圈"]
    func apply(_ image: CIImage, at t: Double, bounds b: CGRect, title: Bool) -> CIImage {
        guard !b.isEmpty else { return image }
        let a=t*2*Double.pi/max(0.1,period), u=min(b.width,b.height)
        var s=1.0, x=0.0, y=0.0, angle=0.0, opacity=1.0
        switch key {
        case "呼吸": s=1+(1-cos(a))*0.044
        case "悬浮": y=0.039*u*sin(a)
        case "左右摇摆": x=0.058*u*sin(a)
        case "钟摆": angle=0.14*sin(a)
        case "蹦跳": y=0.08*u*abs(sin(a/2))
        case "旋转": angle = -a
        case "闪烁": opacity=0.6+0.4*cos(a)
        case "轻震": x=0.01*u*sin(7*a);y=0.007*u*sin(11*a)
        case "波浪": angle=0.087*sin(a);y=0.05*u*sin(2*a)
        case "律动": s=1+0.11*pow(max(0,cos(a)),4);angle=0.054*sin(a)
        case "心动": s=1+0.083*pow(max(0,cos(a)),12)+0.048*pow(max(0,cos(a-1.28)),12)
        case "绕圈": x=0.038*u*cos(a);y=0.038*u*sin(a)
        default: return image
        }
        let center=title && !image.extent.isEmpty ? image.extent : b
        let tr=CGAffineTransform(translationX:center.midX+x,y:center.midY+y).rotated(by:angle)
            .scaledBy(x:s,y:s).translatedBy(x:-center.midX,y:-center.midY)
        var moved=image.transformed(by:tr)
        if opacity < 1 { moved=moved.applyingFilter("CIColorMatrix",parameters:["inputAVector":CIVector(x:0,y:0,z:0,w:opacity)]) }
        return moved.cropped(to:b)
    }
}
