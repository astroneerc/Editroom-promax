import AppKit
import AVFoundation
import ImageIO

/// The library previews a real source frame, without restoring a tab, attaching
/// a player or changing any project. The hero and its tile share a decode.
enum StudioCovers {
    private static let cache = Cache()
    private static let maxSide = 1280

    @MainActor static func cover(for url: URL, revision: Date) async -> NSImage? {
        guard !Task.isCancelled,
              let frame = await cache.image(for: url, revision: revision),
              !Task.isCancelled else { return nil }
        return NSImage(cgImage: frame, size: NSSize(width: frame.width, height: frame.height))
    }

    private actor Cache {
        private let images = NSCache<NSString, CGImage>()
        private var pending: [String: Task<CGImage?, Never>] = [:]

        init() { images.totalCostLimit = 72 * 1024 * 1024 }

        func image(for url: URL, revision: Date) async -> CGImage? {
            let key = "\(revision.timeIntervalSinceReferenceDate.bitPattern)/\(url.standardizedFileURL.path)"
            if let image = images.object(forKey: key as NSString) { return image }
            if let task = pending[key] { return await task.value }
            let task = Task.detached(priority: .utility) { await pickFrame(in: url) }
            pending[key] = task
            let image = await task.value
            pending[key] = nil
            if let image {
                images.setObject(image, forKey: key as NSString, cost: image.bytesPerRow * image.height)
            }
            return image
        }
    }

    private static func pickFrame(in url: URL) async -> CGImage? {
        guard let bytes = try? Data(contentsOf: url, options: .mappedIfSafe),
              let project = try? JSONDecoder().decode(SavedDocument.self, from: bytes).project else { return nil }
        let assets = Dictionary(project.assets.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let shots = Dictionary(grouping: project.clips.filter {
            ($0.kind == .image || $0.kind == .video) && $0.studioHidden != true && $0.duration > 0
        }, by: \.trackID)
        // Give alternate cuts distinguishable, repeatable covers from the opening.
        // Unlike hashValue, this offset won't change when the app restarts.
        let title = url.deletingPathExtension().lastPathComponent.precomposedStringWithCanonicalMapping
        let seed = title.utf8.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }
        var attempts = 0
        for track in project.videoTracks where !track.hidden {
            guard let group = shots[track.id] else { continue }
            let ordered = group.sorted { $0.start < $1.start }
            let offset = Int((seed ^ (seed >> 32)) % UInt64(min(16, ordered.count)))
            for i in ordered.indices {
                let clip = ordered[(i + offset) % ordered.count]
                guard let id = clip.assetID, let asset = assets[id],
                      let source = locate(asset, in: url.deletingLastPathComponent()) else { continue }
                let still = asset.kind == .image
                for fraction in (still || clip.isFreeze || i > 0 ? [0.5] : [0.5, 0.28, 0.74]) {
                    guard attempts < 9 else { return nil }
                    attempts += 1
                    let frame: CGImage?
                    if still {
                        frame = thumbnail(source)
                    } else {
                        let pos = clip.isFreeze ? clip.sourceStart : clip.sourceTime(at: clip.start + clip.duration * fraction)
                        let time = clip.playsBackwards ? asset.duration - pos : pos
                        let upper = max(0, asset.duration - 0.5 / max(1, asset.fps))
                        frame = await video(source, time: min(upper, max(0, time)))
                    }
                    if let frame, hasPicture(frame) { return frame }
                }
            }
        }
        return nil
    }

    private static func locate(_ asset: MediaAsset, in folder: URL) -> URL? {
        let candidates: [String?] = [asset.playablePath, asset.path,
                                     asset.relativePath.map { folder.appendingPathComponent($0).standardizedFileURL.path }]
        for case let path? in candidates where !path.isEmpty && FileManager.default.isReadableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }

    private static func thumbnail(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceThumbnailMaxPixelSize: maxSide,
                                     kCGImageSourceShouldCacheImmediately: true]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }

    private static func video(_ url: URL, time: Double) async -> CGImage? {
        let reader = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        reader.appliesPreferredTrackTransform = true
        reader.maximumSize = CGSize(width: maxSide, height: maxSide)
        reader.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 30)
        reader.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 30)
        return try? await reader.image(at: CMTime(seconds: time, preferredTimescale: 600)).image
    }

    /// Skip leader, fades and flat colour cards. Use a tiny grayscale sample so
    /// testing a candidate doesn't allocate another full-resolution bitmap.
    private static func hasPicture(_ image: CGImage) -> Bool {
        let w = 48, h = 28
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                  bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: CGImageAlphaInfo.none.rawValue), let data = ctx.data else { return false }
        ctx.interpolationQuality = .low
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let pixels = data.assumingMemoryBound(to: UInt8.self)
        var sum = 0, squared = 0
        for i in 0..<(w * h) {
            let value = Int(pixels[i])
            sum += value
            squared += value * value
        }
        let n = w * h
        return sum > 10 * n && sum < 246 * n && squared * n - sum * sum > n * n * 100
    }
}
