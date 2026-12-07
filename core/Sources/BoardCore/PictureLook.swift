import CoreGraphics
import Foundation
import ImageIO

/// How a picture looks at a glance: where its colours sit (12 × 12) and how much of each there is.
/// A simple measure, no AI: it finds pictures with a similar composition and colouring, not similar subjects.
public struct PictureLook: Sendable {
    let layout: [Float]
    let colours: [Float]

    private static let side = 48

    public init?(contentsOf url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 192] as CFDictionary) else { return nil }
        self.init(image)
    }

    public init?(_ image: CGImage) {
        let n = Self.side
        var pixels = [UInt8](repeating: 255, count: n * n * 4)
        let drawn = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n))
            return true
        }
        guard drawn else { return nil }
        var layout = [Float](repeating: 0, count: 12 * 12 * 3)
        var colours = [Float](repeating: 0, count: 64)
        for y in 0..<n {
            for x in 0..<n {
                let i = (y * n + x) * 4
                let (r, g, b) = (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))
                let cell = ((y / 4) * 12 + x / 4) * 3
                layout[cell] += Float(r) / (16 * 255); layout[cell + 1] += Float(g) / (16 * 255); layout[cell + 2] += Float(b) / (16 * 255)
                colours[(r / 64) * 16 + (g / 64) * 4 + b / 64] += 1 / Float(n * n)
            }
        }
        self.layout = layout; self.colours = colours
    }

    /// Zero for the same picture; bigger the less alike.
    public func distance(to other: PictureLook) -> Float {
        var shape: Float = 0, colour: Float = 0
        for i in layout.indices { shape += abs(layout[i] - other.layout[i]) }
        for i in colours.indices { colour += abs(colours[i] - other.colours[i]) }
        return shape / Float(layout.count) + 0.35 * colour
    }
}

extension Library {
    /// The pictures that look most like this one, closest first. Its own versions and texture files are left out.
    public func lookAlikes(of art: Record, looks: [String: PictureLook], limit: Int = 18) -> [PictureGroup] {
        guard let mine = looks[art.id] else { return [] }
        let own = versionKey(art)
        let others = grouped(pictureRecords.filter { versionKey($0) != own && !Search.isTexture($0) })
        return others.compactMap { g in looks[g.main.id].map { (g, mine.distance(to: $0)) } }
            .sorted { ($0.1, $0.0.id) < ($1.1, $1.0.id) }
            .prefix(limit).map(\.0)
    }
}
