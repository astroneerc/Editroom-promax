import CoreImage
import Foundation

/// An effect entirely within a single clip. The two ends can be edited independently.
/// It never changes the edit point, consumes media handles, or moves sound.
struct StudioClipAnimation: Codable, Hashable {
    enum Kind: String, Codable, CaseIterable {
        case fade, zoomIn, zoomOut, focus, rise, spring, slideLeft, slideRight, slideUp, slideDown, tilt, shutter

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
        case .shutter:
            let crop = bounds.insetBy(dx: 0, dy: remaining * bounds.height / 2)
            frame = frame.cropped(to: crop)
            opacity = 1
        }
        if dx != 0 || dy != 0 || scale != 1 || angle != 0 {
            let matrix = CGAffineTransform(translationX: bounds.midX + dx, y: bounds.midY + dy)
                .rotated(by: angle).scaledBy(x: scale, y: scale)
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
