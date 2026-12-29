import CoreImage
import Foundation

/// Orientation and aspect treatment are a base framing step. Existing scale,
/// position and keyframed moves are evaluated separately, in canvas coordinates.
enum StudioGeometry {
    case flipX, flipY, rotate, reset, fill, fit

    static func apply(_ image: CIImage, transform: ClipTransform, bounds: CGRect, content: CGRect) -> CIImage {
        let turn = transform.studioQuarterTurns
        let flipX = transform.studioFlipX == true
        let flipY = transform.studioFlipY == true
        let fill = transform.studioFill == true
        guard turn != 0 || flipX || flipY || fill,
              !bounds.isEmpty, !bounds.isInfinite, !content.isEmpty, !content.isInfinite else { return image }

        // Exact quarter turns keep a 90° edge pixel-aligned. Core Image is y-up,
        // so a positive menu turn sends the top edge to the right.
        let cos: CGFloat, sin: CGFloat
        switch turn {
        case 1: (cos, sin) = (0, 1)
        case 2: (cos, sin) = (-1, 0)
        case 3: (cos, sin) = (0, -1)
        default: (cos, sin) = (1, 0)
        }
        let rotated = turn % 2 == 1
        let width = rotated ? content.height : content.width
        let height = rotated ? content.width : content.height
        let xRatio = bounds.width / width
        let yRatio = bounds.height / height
        let scale = fill ? max(xRatio, yRatio) : min(xRatio, yRatio)
        guard scale.isFinite, scale > 0 else { return image }

        let sx = flipX ? -scale : scale
        let sy = flipY ? -scale : scale
        let linear = CGAffineTransform(a: sx * cos, b: -sy * sin, c: sx * sin, d: sy * cos, tx: 0, ty: 0)
        let m = CGAffineTransform(translationX: -content.midX, y: -content.midY)
            .concatenating(linear)
            .concatenating(CGAffineTransform(translationX: bounds.midX, y: bounds.midY))
        let output = fill ? bounds : content.applying(m).intersection(bounds)
        // Clamp only while resampling. After the crop, a fitted portrait image
        // has transparent margins through which lower tracks remain visible.
        return image.cropped(to: content).clampedToExtent().transformed(by: m).cropped(to: output)
    }
}

private extension ClipTransform {
    var studioQuarterTurns: Int { (((studioTurns ?? 0) % 4) + 4) % 4 }

    mutating func changeGeometry(_ operation: StudioGeometry) {
        switch operation {
        case .flipX: studioFlipX = studioFlipX == true ? nil : true
        case .flipY: studioFlipY = studioFlipY == true ? nil : true
        case .rotate:
            let next = (studioQuarterTurns + 1) % 4
            studioTurns = next == 0 ? nil : next
            // Mirrors operate along screen axes. Rotate the visible result,
            // including a previous mirror, by exchanging its axes with the turn.
            (studioFlipX, studioFlipY) = (studioFlipY, studioFlipX)
        case .reset:
            studioTurns = nil
            studioFlipX = nil
            studioFlipY = nil
        case .fill: studioFill = true
        case .fit: studioFill = nil
        }
    }
}

extension EditorModel {
    private var studioGeometryTargets: Set<UUID> {
        guard !selection.isEmpty else { return [] }
        let picked = project.unlocked(project.studioExpandedGroups(selection))
        return Set(project.clips.compactMap { c in
            picked.contains(c.id) && c.isTransformable ? c.id : nil
        })
    }

    var studioCanTransform: Bool { !studioGeometryTargets.isEmpty }

    func studioGeometry(_ operation: StudioGeometry) {
        let targets = studioGeometryTargets
        guard !targets.isEmpty else { return }
        mutate { p in
            for i in p.clips.indices where targets.contains(p.clips[i].id) {
                var framing = p.clips[i].transform ?? ClipTransform()
                framing.changeGeometry(operation)
                p.clips[i].transform = framing.isIdentity ? nil : framing
            }
        }
    }
}
