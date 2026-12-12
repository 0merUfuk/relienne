import Foundation

public struct Problem: Sendable, Equatable, CustomStringConvertible {
    /// An error means data is wrong or missing. A warning means something to look at.
    public enum Severity: String, Sendable { case error, warning }
    public var severity: Severity
    public var path: String
    public var message: String
    public var description: String { "\(severity.rawValue): \(path): \(message)" }
}

extension Workspace {
    /// Checks the whole board, including changes made without going through the core.
    public func check() throws -> [Problem] {
        var out: [Problem] = []
        func report(_ s: Problem.Severity, _ path: String, _ message: String) { out.append(Problem(severity: s, path: path, message: message)) }
        _ = try settings()

        var all: [String: Record] = [:]
        for folder in ["items", "links", "boards", "purposes"] {
            for ref in records(under: folder) {
                do {
                    guard let r = try readIfPresent(ref) else { continue }
                    try Schema.validate(r, kind: ref.kind)
                    let expected = ref.kind == .board ? ref.boardID! : ref.id
                    if r.id != expected { report(.error, ref.path, "id \"\(r.id)\" doesn't match the file name") }
                    all[ref.path] = r
                } catch { report(.error, ref.path, "\(error)") }
            }
        }
        for (path, r) in all {
            guard let ref = Ref(path: path) else { continue }
            switch ref {
            case .link:
                for key in ["from", "to"] where all["items/\(r[key]?.stringValue ?? "").json"] == nil {
                    report(.error, path, "\"\(key)\" points to something that doesn't exist")
                }
            case .purpose:
                for art in Library.artIDs(r) where all["items/\(art).json"] == nil {
                    report(.error, path, "it lists \(art), which doesn't exist")
                }
            case .placement(let board, let itemID):
                if all["boards/\(board)/board.json"] == nil { report(.error, path, "its canvas doesn't exist") }
                if all["items/\(itemID).json"] == nil { report(.error, path, "its item doesn't exist") }
            case .item where r.status == .locked:
                do {
                    for target in try protectedItems(of: r) {
                        for file in target["files"]?.arrayValue?.compactMap(\.objectValue) ?? [] {
                            let fp = file["fingerprint"]?.stringValue ?? ""
                            let kept = keepURL(fp, name: file["name"]?.stringValue)
                            // With copies turned off there may be none; one that exists must still be right.
                            if !((try? settings().keepLocked) ?? true) && !FileManager.default.fileExists(atPath: kept.path) { continue }
                            if (try? Self.fingerprint(of: kept)) != fp {
                                report(.error, path, "locked, but the protected copy of \(target.id) is missing or changed")
                            }
                        }
                    }
                } catch { report(.error, path, "\(error)") }
            default: break
            }
        }

        // The log against the files.
        var lastLogged: [String: Int] = [:]
        var lastContent: [String: Fields] = [:]
        if let data = try? Data(contentsOf: logURL) {
            for (n, line) in data.split(separator: 0x0A).enumerated() {
                guard let e = try? JSONDecoder().decode(ActivityEntry.self, from: Data(line)) else {
                    report(.warning, "activity/log.jsonl", "line \(n + 1) can't be read (an interrupted write)"); continue
                }
                if e.toRev >= lastLogged[e.path] ?? 0 { lastLogged[e.path] = e.toRev; lastContent[e.path] = e.after }
            }
        }
        for (path, r) in all {
            let logged = lastLogged[path] ?? 0
            if r.rev > logged { report(.error, path, "rev \(r.rev) isn't in the log: it was changed without going through the core") }
            if r.rev == logged, let expected = lastContent[path], !Self.sameJSON(expected, r.fields) {
                report(.error, path, "the content differs from the log: it was changed without going through the core")
            }
            if r.rev < logged { report(.warning, path, "a change to rev \(logged) was logged but not saved (interrupted); the log keeps it") }
        }
        for (path, logged) in lastLogged where all[path] == nil {
            if !FileManager.default.fileExists(atPath: url.appendingPathComponent(path).path) {
                report(logged == 1 ? .warning : .error, path, logged == 1 ? "logged but not there (creation interrupted, or the file was removed); the log keeps it" : "the file is gone; the log keeps its last value")
            }
        }
        if let names = FileManager.default.enumerator(atPath: url.path) {
            for case let name as String in names where (name as NSString).lastPathComponent.hasPrefix(".tmp-") {
                report(.warning, name, "leftover temporary file")
            }
        }
        return out.sorted { ($0.path, $0.message) < ($1.path, $1.message) }
    }
}
