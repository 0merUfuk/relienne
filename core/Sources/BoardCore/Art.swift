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

private final class Remembered: @unchecked Sendable {
    private let lock = NSLock()
    private var known: [String: String] = [:]
    func get(_ key: String) -> String? { lock.lock(); defer { lock.unlock() }; return known[key] }
    func set(_ key: String, _ value: String) { lock.lock(); defer { lock.unlock() }; known[key] = value }
}

extension Workspace {
    public static func fingerprint(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file); defer { try? handle.close() }
        var hash = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hash.update(data: chunk) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static let remembered = Remembered()

    /// For showing things: a file whose size and date haven't changed isn't read again. A model can be 60 MB.
    static func rememberedFingerprint(of file: URL) throws -> String {
        let v = try URL(fileURLWithPath: file.path).resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let key = "\(file.path)|\(v.fileSize ?? -1)|\(v.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        if let known = remembered.get(key) { return known }
        let fp = try fingerprint(of: file)
        remembered.set(key, fp)
        return fp
    }

    /// Adds a picture, video or 3D model as a candidate. The same file always gets the same id, so adding it again
    /// (for example from another worktree) only remembers the extra place it lives.
    @discardableResult
    public func addArt(_ file: URL, title: String? = nil, topic: String? = nil, iteration: String? = nil,
                       blender: Blender? = .installed(), by actor: Actor) throws -> Record {
        let file = file.standardizedFileURL
        let fp = try Self.fingerprint(of: file)
        let id = "art-" + fp.prefix(20)
        // A file already on the board needs no new still; drawing a model takes seconds.
        if (try? item(id)) == nil {
            let still = try Still.of(file, blender: blender)
            let thumbPath = "thumbs/\(fp).jpg"
            if !FileManager.default.fileExists(atPath: url.appendingPathComponent(thumbPath).path) {
                try Disk.replace(url.appendingPathComponent(thumbPath), with: still.data)
            }
            var held: [String: JSONValue] = [
                "fingerprint": .string(fp), "name": .string(file.lastPathComponent), "paths": [.string(file.path)],
                "thumb": .string(thumbPath), "width": .int(still.width), "height": .int(still.height)]
            if let media = Media(fileExtension: file.pathExtension), media != .picture { held["media"] = .string(media.rawValue) }
            if let seconds = still.seconds { held["seconds"] = .int(seconds) }
            var fields: Fields = ["status": "candidate", "files": [.object(held)]]
            if let topic { fields["topic"] = .string(topic) }
            if let iteration { fields["iteration"] = .string(iteration) }
            do {
                return try addItem(.art, title: title ?? file.deletingPathExtension().lastPathComponent, id: id, fields: fields, by: actor)
            } catch CoreError.alreadyExists {}
        }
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

    /// The first remembered path that still holds exactly this picture, else the protected copy.
    public func original(of record: Record) -> Original {
        guard let file = record["files"]?.arrayValue?.first?.objectValue, let fp = file["fingerprint"]?.stringValue else { return .missing }
        for path in file["paths"]?.arrayValue?.compactMap(\.stringValue) ?? [] {
            let u = URL(fileURLWithPath: path)
            if (try? Self.rememberedFingerprint(of: u)) == fp { return .original(u) }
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

    /// Makes the protected copies that are missing, after the owner turns copies back on. Returns what couldn't be copied.
    public func keepEveryLockedOriginal() -> [String] {
        ((try? find(Query(includeArchived: true))) ?? []).filter { $0.status == .locked }.compactMap { record in
            do { try keepOriginals(of: record); return nil } catch { return "\(record.title): \(error)" }
        }
    }

    func keepOriginals(of record: Record) throws {
        guard try settings().keepLocked else { return }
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
}
