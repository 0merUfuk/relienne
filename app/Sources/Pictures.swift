import BoardCore
import ImageIO
import SwiftUI

/// Loads previews off the main thread and keeps recent ones in memory.
final class ImageStore: @unchecked Sendable {
    static let shared = ImageStore()
    private let cache = NSCache<NSString, NSImage>()
    private let ratios = NSCache<NSString, NSNumber>()
    private let palettes = NSCache<NSString, NSArray>()
    private init() { cache.countLimit = 700; ratios.countLimit = 2000; palettes.countLimit = 800 }

    func cached(_ url: URL, side: Int) -> NSImage? { cache.object(forKey: "\(side)|\(url.path)" as NSString) }

    /// Fast image-header natural aspect ratio (`width / height`) without decoding pixels.
    func aspectRatio(of url: URL) -> Double? {
        if let hit = ratios.object(forKey: url.path as NSString) { return hit.doubleValue }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Double,
              let h = props[kCGImagePropertyPixelHeight] as? Double, h > 0 else { return nil }
        let ratio = w / h
        ratios.setObject(NSNumber(value: ratio), forKey: url.path as NSString)
        return ratio
    }

    /// Extracts up to `count` distinct dominant `#RRGGBB` hex colors by downsampling to 24x24.
    func palette(of url: URL, count: Int = 5) -> [String] {
        if let hit = palettes.object(forKey: url.path as NSString) as? [String] { return Array(hit.prefix(count)) }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 48,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary) else { return [] }

        let size = 24
        var rgba = [UInt8](repeating: 0, count: size * size * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: &rgba, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: size, height: size))

        // Quantize into 32-step buckets so dominant hues stand out cleanly.
        var bins: [Int: (r: Int, g: Int, b: Int, weight: Int)] = [:]
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let a = Int(rgba[i + 3])
            guard a > 128 else { continue }
            let r = Int(rgba[i]), g = Int(rgba[i + 1]), b = Int(rgba[i + 2])
            let qr = r >> 5, qg = g >> 5, qb = b >> 5
            let key = (qr << 10) | (qg << 5) | qb
            // Favor saturated midtones slightly over flat gray/white backgrounds.
            let spread = max(r, g, b) - min(r, g, b)
            let w = 1 + (spread > 28 ? 2 : 0)
            var cur = bins[key] ?? (0, 0, 0, 0)
            cur.r += r * w; cur.g += g * w; cur.b += b * w; cur.weight += w
            bins[key] = cur
        }

        let sorted = bins.values.sorted { $0.weight > $1.weight }
        var picked: [(r: Int, g: Int, b: Int)] = []
        for b in sorted {
            let cand = (b.r / b.weight, b.g / b.weight, b.b / b.weight)
            let distinct = picked.allSatisfy { p in
                let dr = cand.0 - p.0, dg = cand.1 - p.1, db = cand.2 - p.2
                return dr * dr + dg * dg + db * db > 58 * 58
            }
            if distinct {
                picked.append(cand)
                if picked.count >= count { break }
            }
        }
        let hexes = picked.map { String(format: "#%02X%02X%02X", $0.0, $0.1, $0.2) }
        palettes.setObject(hexes as NSArray, forKey: url.path as NSString)
        return hexes
    }

    func load(_ url: URL, side: Int) async -> NSImage? {
        if let hit = cached(url, side: side) { return hit }
        let cg = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            return CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: side, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
        }.value
        guard let cg else { return nil }
        let image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        cache.setObject(image, forKey: "\(side)|\(url.path)" as NSString)
        return image
    }
}

/// A picture that fills its frame. Its size comes from the frame, never from the image.
struct FilePicture: View {
    let url: URL?
    var side = 640
    var fit = false
    @State private var image: NSImage?

    var body: some View {
        Color.primary.opacity(0.06)
            .overlay {
                if let image { Image(nsImage: image).resizable().aspectRatio(contentMode: fit ? .fit : .fill) }
                else { Image(systemName: "photo").foregroundStyle(.quaternary) }
            }
            .clipped()
            .task(id: url) {
                guard let url else { image = nil; return }
                image = ImageStore.shared.cached(url, side: side)
                if image == nil { image = await ImageStore.shared.load(url, side: side) }
            }
    }
}

/// Says that a still stands for a video or a 3D model.
struct MediaMark: View {
    let art: Record
    var small = false
    var padded = true

    var body: some View {
        let media = Media.of(art)
        if media != .picture {
            HStack(spacing: 4) {
                Image(systemName: media == .video ? "play.fill" : "cube.fill")
                if !small { Text(media == .video ? Self.length(Media.seconds(of: art)) : "3D").monospacedDigit() }
            }
            .font(.system(size: small ? 9 : 11, weight: .semibold)).foregroundStyle(.white)
            .padding(.horizontal, small ? 5 : 8).padding(.vertical, 3)
            .background(.black.opacity(0.6), in: Capsule()).padding(padded ? (small ? 5 : 8) : 0)
        }
    }

    static func length(_ seconds: Int?) -> String {
        guard let seconds else { return "Video" }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// "3 pictures · 2 videos · 5 3D models"
    static func count(_ arts: [Record]) -> String {
        let parts = [(Media.picture, "picture"), (.video, "video"), (.model, "3D model")].compactMap { media, word -> String? in
            let n = arts.filter { Media.of($0) == media }.count
            return n == 0 ? nil : "\(n) \(word)\(n == 1 ? "" : "s")"
        }
        return parts.isEmpty ? "0 pictures" : parts.joined(separator: " · ")
    }
}

/// The locked and chosen marks used everywhere.
struct Pin: View {
    let status: Status?
    var body: some View {
        HStack(spacing: 5) {
            switch status {
            case .locked: Circle().fill(Theme.accent).frame(width: 7, height: 7); Text("Locked").foregroundStyle(Theme.accentText)
            case .chosen: Circle().strokeBorder(.secondary, lineWidth: 1.5).frame(width: 7, height: 7); Text("Chosen").foregroundStyle(.secondary)
            case .superseded: Text("Replaced").foregroundStyle(.tertiary)
            default: Circle().fill(.tertiary).frame(width: 5, height: 5); Text("Candidate").foregroundStyle(.tertiary)
            }
        }
        .font(.system(size: 11, weight: .semibold)).fixedSize()
    }
}
