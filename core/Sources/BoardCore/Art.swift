import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Where a picture can be shown from right now.
public enum Original: Sendable, Equatable {
    case original(URL)
    /// The original moved; this is the protected copy made when it was locked.
    case kept(URL)
    /// Neither is available. The saved preview can still be shown.
    case missing
}

extension Workspace {
    public static func fingerprint(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file); defer { try? handle.close() }
        var hash = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hash.update(data: chunk) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Adds a picture as a candidate. The same picture always gets the same id, so adding it again
    /// (for example from another worktree) only remembers the extra place it lives.
    @discardableResult
    public func addArt(_ file: URL, title: String? = nil, topic: String? = nil, iteration: String? = nil, by actor: Actor) throws -> Record {
        let file = file.standardizedFileURL
        let fp = try Self.fingerprint(of: file)
        let (thumb, width, height) = try Self.preview(of: file)
        let thumbPath = "thumbs/\(fp).jpg"
        if !FileManager.default.fileExists(atPath: url.appendingPathComponent(thumbPath).path) {
            try Disk.replace(url.appendingPathComponent(thumbPath), with: thumb)
        }
        let id = "art-" + fp.prefix(20)
        var fields: Fields = ["status": "candidate", "files": [.object([
            "fingerprint": .string(fp), "name": .string(file.lastPathComponent), "paths": [.string(file.path)],
            "thumb": .string(thumbPath), "width": .int(width), "height": .int(height)])]]
        if let topic { fields["topic"] = .string(topic) }
        if let iteration { fields["iteration"] = .string(iteration) }
        do {
            return try addItem(.art, title: title ?? file.deletingPathExtension().lastPathComponent, id: id, fields: fields, by: actor)
        } catch CoreError.alreadyExists {
            while true {
                let current = try item(id)
                // A locked record isn't touched by a session just because it saw another copy.
                if current.status == .locked && actor.role == .session { return current }
                var files = current["files"]?.arrayValue ?? []
                guard var first = files.first?.objectValue else { throw CoreError.corrupt("items/\(id).json has no file") }
                var paths = first["paths"]?.arrayValue ?? []
                if paths.contains(.string(file.path)) { return current }
                paths.append(.string(file.path)); first["paths"] = .array(paths); files[0] = .object(first)
                do { return try update(id, rev: current.rev, set: ["files": .array(files)], by: actor, action: "found another copy") }
                catch CoreError.stale { continue }
            }
        }
    }

    /// The first remembered path that still holds exactly this picture, else the protected copy.
    public func original(of record: Record) -> Original {
        guard let file = record["files"]?.arrayValue?.first?.objectValue, let fp = file["fingerprint"]?.stringValue else { return .missing }
        for path in file["paths"]?.arrayValue?.compactMap(\.stringValue) ?? [] {
            let u = URL(fileURLWithPath: path)
            if (try? Self.fingerprint(of: u)) == fp { return .original(u) }
        }
        let kept = keepURL(fp, name: file["name"]?.stringValue)
        if (try? Self.fingerprint(of: kept)) == fp { return .kept(kept) }
        return .missing
    }

    func keepURL(_ fingerprint: String, name: String?) -> URL {
        var ext = (name as NSString?)?.pathExtension.lowercased() ?? ""
        if ext.isEmpty || ext.count > 5 || !ext.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) { ext = "bin" }
        let name = Schema.isValidFingerprint(fingerprint) ? fingerprint : "invalid"
        return url.appendingPathComponent("keep/\(name).\(ext)")
    }

    /// The items whose pictures a locked record protects: itself, plus the art a decision is about.
    func protectedItems(of record: Record) throws -> [Record] {
        [record] + (try (record["art"]?.arrayValue?.compactMap(\.stringValue) ?? []).map { try item($0) })
    }

    func keepOriginals(of record: Record) throws {
        for target in try protectedItems(of: record) {
            for file in target["files"]?.arrayValue?.compactMap(\.objectValue) ?? [] {
                guard let fp = file["fingerprint"]?.stringValue else { continue }
                let destination = keepURL(fp, name: file["name"]?.stringValue)
                if (try? Self.fingerprint(of: destination)) == fp { continue }
                let source = file["paths"]?.arrayValue?.compactMap(\.stringValue)
                    .map { URL(fileURLWithPath: $0) }.first { (try? Self.fingerprint(of: $0)) == fp }
                guard let source else { throw CoreError.notAllowed("can't lock \(record.id): the original of \(target.id) can't be found, so no protected copy can be made") }
                try Disk.replace(destination, with: Data(contentsOf: source))
            }
        }
    }

    static func preview(of file: URL, maxSide: Int = 640) throws -> (Data, Int, Int) {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maxSide,
                kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
        else { throw CoreError.invalid("\(file.lastPathComponent) isn't a picture this Mac can read") }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { throw CoreError.corrupt("preview") }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw CoreError.corrupt("preview") }
        return (out as Data, w, h)
    }
}
