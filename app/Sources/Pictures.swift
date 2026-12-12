import BoardCore
import ImageIO
import SwiftUI

/// Loads previews off the main thread and keeps recent ones in memory.
final class ImageStore: @unchecked Sendable {
    static let shared = ImageStore()
    private let cache = NSCache<NSString, NSImage>()
    private init() { cache.countLimit = 700 }

    func cached(_ url: URL, side: Int) -> NSImage? { cache.object(forKey: "\(side)|\(url.path)" as NSString) }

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

    var body: some View {
        let media = Media.of(art)
        if media != .picture {
            HStack(spacing: 4) {
                Image(systemName: media == .video ? "play.fill" : "cube.fill")
                if !small { Text(media == .video ? Self.length(Media.seconds(of: art)) : "3D").monospacedDigit() }
            }
            .font(.system(size: small ? 9 : 11, weight: .semibold)).foregroundStyle(.white)
            .padding(.horizontal, small ? 5 : 8).padding(.vertical, small ? 3 : 3)
            .background(.black.opacity(0.6), in: Capsule()).padding(small ? 5 : 8)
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
