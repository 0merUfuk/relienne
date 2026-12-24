import Foundation

public struct Settings: Sendable, Equatable {
    public var game: String
    public var sourceRoots: [String]
    /// Whether sessions may lock (or change locked things) when they quote the owner's words.
    public var sessionsMayLock: Bool
    /// Whether sessions may add "Needs You" items.
    public var sessionsMayAsk: Bool = true
    /// The jobs approaches are grouped under, in the order to show them.
    public var jobs: [String] = []
    /// Off while the owner has paused this game: its folders aren't looked at.
    public var watching: Bool = true
    /// Whether session copies of the game (git branches) are looked in too.
    public var sessionBranches: Bool = true
    /// Whether locking keeps a protected copy of the original with the board.
    public var keepLocked: Bool = true
    /// A notes file sessions write to, shown with the activity.
    public var sessionNotes: String? = nil
}

/// The only code that writes a board. The app, the command line and any future plug-in all go through it.
public final class Workspace: Sendable {
    public let url: URL

    private init(url: URL) { self.url = url }

    // MARK: open and create

    public static func create(at url: URL, game: String, sourceRoots: [String] = []) throws -> Workspace {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: url.appendingPathComponent("manifest.json").path) else { throw CoreError.alreadyExists(url.path) }
        for dir in ["items", "links", "boards", "purposes", "activity", "thumbs", "keep", ".locks"] {
            try fm.createDirectory(at: url.appendingPathComponent(dir), withIntermediateDirectories: true)
        }
        // If someone versions a board with git, two histories of the log are both kept, and locks are ignored.
        try Disk.replace(url.appendingPathComponent(".gitattributes"), with: Data("activity/log.jsonl merge=union\n".utf8))
        try Disk.replace(url.appendingPathComponent(".gitignore"), with: Data(".locks/\n.tmp-*\n".utf8))
        let ws = Workspace(url: url)
        try ws.writeManifest(Settings(game: game, sourceRoots: sourceRoots, sessionsMayLock: true))
        return ws
    }

    public static func open(at url: URL) throws -> Workspace {
        let ws = Workspace(url: url)
        _ = try ws.settings()
        try FileManager.default.createDirectory(at: url.appendingPathComponent(".locks"), withIntermediateDirectories: true)
        return ws
    }

    /// What was seen in the game folders last time. A cache and a reading list, not board content.
    private var syncFile: URL { url.appendingPathComponent(".sync/state.json") }
    public func syncState() -> Data? { try? Data(contentsOf: syncFile) }
    public func saveSyncState(_ data: Data) throws { try Disk.replace(syncFile, with: data) }

    public func settings() throws -> Settings {
        let file = url.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: file) else { throw CoreError.notFound("no board at \(url.path)") }
        guard let m = try? JSONDecoder().decode(Fields.self, from: data), let format = m["format"]?.intValue, let game = m["game"]?.stringValue
        else { throw CoreError.corrupt("manifest.json") }
        guard format <= Product.formatVersion else { throw CoreError.unsupportedFormat(format) }
        return Settings(game: game, sourceRoots: m["sourceRoots"]?.arrayValue?.compactMap(\.stringValue) ?? [],
                        sessionsMayLock: m["sessionsMayLock"]?.boolValue ?? false, sessionsMayAsk: m["sessionsMayAsk"]?.boolValue ?? true,
                        jobs: m["jobs"]?.arrayValue?.compactMap(\.stringValue) ?? [],
                        watching: m["watching"]?.boolValue ?? true, sessionBranches: m["sessionBranches"]?.boolValue ?? true,
                        keepLocked: m["keepLocked"]?.boolValue ?? true, sessionNotes: m["sessionNotes"]?.stringValue)
    }

    public func setSessionsMayAsk(_ allowed: Bool, by actor: Actor) throws {
        guard actor.role == .owner else { throw CoreError.notAllowed("only the owner can change what sessions may do") }
        try Disk.locked(lockURL("manifest")) {
            var s = try settings(); s.sessionsMayAsk = allowed; try writeManifest(s)
        }
    }

    public func setSessionsMayLock(_ allowed: Bool, by actor: Actor) throws {
        guard actor.role == .owner else { throw CoreError.notAllowed("only the owner can change what sessions may do") }
        try Disk.locked(lockURL("manifest")) {
            var s = try settings(); s.sessionsMayLock = allowed; try writeManifest(s)
        }
    }

    /// The order jobs are shown in. A name that no approach uses is simply not shown.
    public func setJobs(_ jobs: [String]) throws {
        try Disk.locked(lockURL("manifest")) {
            var s = try settings(); s.jobs = jobs; try writeManifest(s)
        }
    }

    /// The owner's own choices about this game.
    public func changeSettings(by actor: Actor, _ edit: (inout Settings) -> Void) throws {
        guard actor.role == .owner else { throw CoreError.notAllowed("only the owner can change a game's settings") }
        try Disk.locked(lockURL("manifest")) {
            var s = try settings(); edit(&s); try writeManifest(s)
        }
    }

    private func writeManifest(_ s: Settings) throws {
        // Fields this version doesn't know are kept, as in every other record.
        var m = (try? JSONDecoder().decode(Fields.self, from: Data(contentsOf: url.appendingPathComponent("manifest.json")))) ?? [:]
        m.merge(["format": .int(Product.formatVersion), "game": .string(s.game), "sourceRoots": .array(s.sourceRoots.map { .string($0) }),
                 "sessionsMayLock": .bool(s.sessionsMayLock), "sessionsMayAsk": .bool(s.sessionsMayAsk)]) { $1 }
        // Written only when they differ from the usual, so a board that never changed them stays as it was.
        for (key, off) in [("watching", !s.watching), ("sessionBranches", !s.sessionBranches), ("keepLocked", !s.keepLocked)] { m[key] = off ? false : nil }
        m["sessionNotes"] = s.sessionNotes.map { .string($0) }
        if !s.jobs.isEmpty { m["jobs"] = .array(s.jobs.map { .string($0) }) }
        try Disk.replace(url.appendingPathComponent("manifest.json"), with: JSONValue.encoder(pretty: true).encode(m))
    }

    // MARK: reading

    public func read(_ ref: Ref) throws -> Record {
        try ref.checkIDs()
        guard let r = try readIfPresent(ref) else { throw CoreError.notFound(ref.path) }
        return r
    }

    func readIfPresent(_ ref: Ref) throws -> Record? {
        let file = url.appendingPathComponent(ref.path)
        let data: Data
        do { data = try Data(contentsOf: file) }
        catch CocoaError.fileReadNoSuchFile { return nil }
        guard let fields = try? JSONDecoder().decode(Fields.self, from: data) else { throw CoreError.corrupt(ref.path) }
        if let v = fields["format"]?.intValue, v > Product.formatVersion { throw CoreError.unsupportedFormat(v) }
        return Record(fields)
    }

    public func item(_ id: String) throws -> Record { try read(.item(id)) }

    // MARK: the one write path

    enum Expect { case new, rev(Int), newOrArchived }

    /// Every change goes through here: lock, compare the revision, check the rules, log the old value, replace the file.
    @discardableResult
    func write(_ ref: Ref, expect: Expect, action: String, by actor: Actor, ownerSaid: String? = nil,
               _ change: (Record?) throws -> Fields) throws -> Record {
        try ref.checkIDs()
        let said = ownerSaid?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
        return try Disk.locked(lockURL(ref.path)) {
            let old = try readIfPresent(ref)
            switch expect {
            case .new: if old != nil { throw CoreError.alreadyExists(ref.path) }
            case .newOrArchived: if let old, !old.isArchived { throw CoreError.alreadyExists(ref.path) }
            case .rev(let n):
                guard let old else { throw CoreError.notFound(ref.path) }
                guard old.rev == n else { throw CoreError.stale(id: ref.id, expected: n, current: old.rev) }
            }
            var fields = try change(old)
            let now = Self.timestamp()
            fields["id"] = .string(ref.id)
            fields["rev"] = .int((old?.rev ?? 0) + 1)
            fields["format"] = .int(Product.formatVersion)
            fields["created"] = old?["created"] ?? .string(now)
            fields["updated"] = .string(now)
            var next = Record(fields)
            try Schema.validate(next, kind: ref.kind)
            // A different picture is a different thing. This also stops a locked decision's art being swapped underneath it.
            if let old, ref.kind == .item, !Self.fingerprints(old).isEmpty, Self.fingerprints(old) != Self.fingerprints(next) {
                throw CoreError.notAllowed("the picture in \(ref.id) can't be replaced; add the new picture as its own item")
            }
            if old == nil, next.type == .need, actor.role == .session, !(try settings().sessionsMayAsk) {
                throw CoreError.notAllowed("sessions may not add Needs You items; the owner has turned that off")
            }
            if ref.kind == .item { next = try applyDecisionRules(old: old, new: next, actor: actor, ownerSaid: said, at: now) }
            if ref.kind == .purpose { next = try applyConfirmRules(old: old, new: next, actor: actor, ownerSaid: said, at: now) }

            // Logged before the file is replaced: if we're interrupted, the old value is never lost.
            let entry = ActivityEntry(entry: Self.newID("a"), at: now, role: actor.role.rawValue, actor: actor.name, action: action,
                                      path: ref.path, fromRev: old?.rev ?? 0, toRev: next.rev, ownerSaid: said, before: old?.fields, after: next.fields)
            let line = try JSONValue.encoder(pretty: false).encode(entry)
            try Disk.locked(lockURL("activity")) { try Disk.appendLine(logURL, line) }
            try Disk.replace(url.appendingPathComponent(ref.path), with: JSONValue.encoder(pretty: true).encode(next.fields))
            return next
        }
    }

    /// Who may lock, and who may touch something that is locked.
    private func applyDecisionRules(old: Record?, new: Record, actor: Actor, ownerSaid: String?, at: String) throws -> Record {
        var out = new
        let wasLocked = old?.status == .locked
        let locking = new.status == .locked && !wasLocked
        if actor.role == .session && (locking || wasLocked) {
            let what = locking ? "lock \(new.id)" : "change \(new.id), which is locked"
            guard try settings().sessionsMayLock else { throw CoreError.notAllowed("sessions may not \(what); the owner has turned that off") }
            guard ownerSaid != nil else { throw CoreError.notAllowed("to \(what), quote the owner's own words (ownerSaid)") }
        }
        // Only the core writes "decision": callers can't forge who decided.
        if old?.status != new.status, let status = new.status {
            var d: Fields = ["status": .string(status.rawValue), "role": .string(actor.role.rawValue), "by": .string(actor.name), "at": .string(at)]
            if let ownerSaid { d["ownerSaid"] = .string(ownerSaid) }
            out.fields["decision"] = .object(d)
        } else {
            out.fields["decision"] = old?["decision"]
        }
        // Locked pictures get a protected copy, including any picture added to something already locked.
        if new.status == .locked { try keepOriginals(of: new) }
        return out
    }

    /// A session suggests approaches. Confirming one, or changing one the owner confirmed, needs the owner's words.
    private func applyConfirmRules(old: Record?, new: Record, actor: Actor, ownerSaid: String?, at: String) throws -> Record {
        var out = new
        if actor.role == .session, ownerSaid == nil, new.status == .chosen || old?.status == .chosen {
            throw CoreError.notAllowed("only the owner confirms an approach; to change \(new.id), quote the owner's own words (ownerSaid)")
        }
        if old?.status != new.status, let status = new.status {
            var d: Fields = ["status": .string(status.rawValue), "role": .string(actor.role.rawValue), "by": .string(actor.name), "at": .string(at)]
            if let ownerSaid { d["ownerSaid"] = .string(ownerSaid) }
            out.fields["decision"] = .object(d)
        } else {
            out.fields["decision"] = old?["decision"]
        }
        return out
    }

    // MARK: items

    static let reserved: Set<String> = ["id", "rev", "format", "created", "updated", "decision"]

    @discardableResult
    public func addItem(_ type: ItemType, title: String, id: String? = nil, fields extra: Fields = [:], by actor: Actor, ownerSaid: String? = nil) throws -> Record {
        let id = id ?? Self.newID(type.rawValue)
        return try write(.item(id), expect: .new, action: "add \(type.rawValue)", by: actor, ownerSaid: ownerSaid) { _ in
            var f = extra.filter { !Self.reserved.contains($0.key) }
            f["type"] = .string(type.rawValue); f["title"] = .string(title)
            return f
        }
    }

    /// Changes some fields. `set` values of `.null` remove a field.
    @discardableResult
    public func update(_ id: String, rev: Int, set: Fields, by actor: Actor, ownerSaid: String? = nil, action: String = "edit") throws -> Record {
        let blocked = Self.reserved.union(["type"]).intersection(set.keys)
        guard blocked.isEmpty else { throw CoreError.invalid("these fields can't be set directly: \(blocked.sorted().joined(separator: ", "))") }
        return try write(.item(id), expect: .rev(rev), action: action, by: actor, ownerSaid: ownerSaid) { old in
            var f = old!.fields
            for (k, v) in set { f[k] = v == .null ? nil : v }
            return f
        }
    }

    @discardableResult
    public func setStatus(_ id: String, rev: Int, to status: Status, by actor: Actor, ownerSaid: String? = nil, page: String? = nil) throws -> Record {
        var set: Fields = ["status": .string(status.rawValue)]
        if let page { set["page"] = .string(page) }
        return try update(id, rev: rev, set: set, by: actor, ownerSaid: ownerSaid, action: "mark \(status.rawValue)")
    }

    /// Hides a thing. Nothing is ever deleted.
    @discardableResult
    public func archive(_ id: String, rev: Int, by actor: Actor, ownerSaid: String? = nil) throws -> Record {
        try update(id, rev: rev, set: ["archived": true], by: actor, ownerSaid: ownerSaid, action: "archive")
    }

    // MARK: links, canvases, cards, frames

    @discardableResult
    public func link(_ from: String, _ to: String, label: String, by actor: Actor) throws -> Record {
        for end in [from, to] where try item(end).isArchived { throw CoreError.invalid("\(end) is archived") }
        guard from != to else { throw CoreError.invalid("a thing can't be linked to itself") }
        return try write(.link(Self.newID("link")), expect: .new, action: "connect", by: actor) { _ in
            ["from": .string(from), "to": .string(to), "label": .string(label)]
        }
    }

    @discardableResult
    public func createBoard(_ id: String, title: String, by actor: Actor) throws -> Record {
        try write(.board(id), expect: .new, action: "new canvas", by: actor) { _ in ["title": .string(title)] }
    }

    /// Puts an item on a canvas (or brings a removed card back).
    @discardableResult
    public func place(_ itemID: String, on board: String, x: Double, y: Double, width: Double,
                      height: Double? = nil, z: Double? = nil, tint: String? = nil, by actor: Actor) throws -> Record {
        _ = try read(.board(board)); _ = try item(itemID)
        return try write(.placement(board: board, item: itemID), expect: .newOrArchived, action: "place", by: actor) { old in
            var f = old?.fields ?? [:]
            f["archived"] = nil; f["item"] = .string(itemID); f["x"] = .double(x); f["y"] = .double(y); f["width"] = .double(width)
            f["height"] = height.map(JSONValue.double)
            f["z"] = z.map(JSONValue.double)
            f["tint"] = tint.map(JSONValue.string)
            return f
        }
    }

    @discardableResult
    public func move(_ itemID: String, on board: String, rev: Int, x: Double, y: Double,
                     width: Double? = nil, height: Double? = nil, clearHeight: Bool = false,
                     z: Double? = nil, clearZ: Bool = false,
                     tint: String? = nil, clearTint: Bool = false, by actor: Actor) throws -> Record {
        try write(.placement(board: board, item: itemID), expect: .rev(rev), action: width != nil ? "resize" : "move", by: actor) { old in
            var f = old!.fields; f["x"] = .double(x); f["y"] = .double(y)
            if let width { f["width"] = .double(width) }
            if let height { f["height"] = .double(height) } else if clearHeight { f["height"] = nil }
            if let z { f["z"] = .double(z) } else if clearZ { f["z"] = nil }
            if let tint { f["tint"] = .string(tint) } else if clearTint { f["tint"] = nil }
            return f
        }
    }

    /// Takes a card off a canvas. The item itself is untouched.
    @discardableResult
    public func removeFromBoard(_ itemID: String, on board: String, rev: Int, by actor: Actor) throws -> Record {
        try write(.placement(board: board, item: itemID), expect: .rev(rev), action: "remove from canvas", by: actor) { old in
            var f = old!.fields; f["archived"] = true; return f
        }
    }

    @discardableResult
    public func addFrame(on board: String, title: String, x: Double, y: Double, width: Double, height: Double, by actor: Actor) throws -> Record {
        _ = try read(.board(board))
        return try write(.frame(board: board, id: Self.newID("frame")), expect: .new, action: "new frame", by: actor) { _ in
            ["title": .string(title), "x": .double(x), "y": .double(y), "width": .double(width), "height": .double(height)]
        }
    }

    // MARK: undo

    /// Puts back what one change replaced. Refused if the record has changed again since.
    @discardableResult
    public func undo(_ entryID: String, by actor: Actor, ownerSaid: String? = nil) throws -> Record {
        guard let e = try activity().first(where: { $0.entry == entryID }), let ref = Ref(path: e.path) else { throw CoreError.notFound("activity \(entryID)") }
        return try write(ref, expect: .rev(e.toRev), action: "undo", by: actor, ownerSaid: ownerSaid) { current in
            guard Self.sameJSON(current!.fields, e.after) else { throw CoreError.notAllowed("\(ref.id) isn't what that change left behind, so it can't be undone") }
            if let before = e.before { return before }
            var f = current!.fields; f["archived"] = true; return f   // undoing an addition hides it
        }
    }

    /// What really happened, newest last. A change that was logged but never saved (a force quit between
    /// the two) is left out; the log still holds it. Unreadable lines are reported by `check()`.
    public func activity() throws -> [ActivityEntry] {
        guard let data = try? Data(contentsOf: logURL) else { return [] }
        let decoder = JSONDecoder()
        let all = data.split(separator: 0x0A).compactMap { try? decoder.decode(ActivityEntry.self, from: Data($0)) }
        // If two lines claim the same revision of a record, the later one is the write that was saved.
        var last: [String: Int] = [:]
        for (i, e) in all.enumerated() { last["\(e.path)#\(e.toRev)"] = i }
        var saved: [String: Int?] = [:]
        return all.enumerated().compactMap { i, e in
            guard last["\(e.path)#\(e.toRev)"] == i, let ref = Ref(path: e.path) else { return nil }
            if saved[e.path] == nil { saved[e.path] = .some((try? readIfPresent(ref))?.rev) }
            if let rev = saved[e.path] ?? nil { return e.toRev <= rev ? e : nil }
            return e.toRev == 1 ? nil : e      // never created; or removed from outside, so keep its history
        }
    }

    /// Compared as written JSON, so 40.0 and 40 count as the same number.
    static func sameJSON(_ a: Fields, _ b: Fields) -> Bool {
        let e = JSONValue.encoder(pretty: false)
        return (try? e.encode(a)) == (try? e.encode(b))
    }

    private static func fingerprints(_ r: Record) -> [String] {
        r["files"]?.arrayValue?.compactMap { $0.objectValue?["fingerprint"]?.stringValue } ?? []
    }

    // MARK: paths and ids

    var logURL: URL { url.appendingPathComponent("activity/log.jsonl") }
    func lockURL(_ name: String) -> URL { url.appendingPathComponent(".locks/\(name.replacingOccurrences(of: "/", with: "_")).lock") }

    static func newID(_ prefix: String) -> String {
        "\(prefix)-" + UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "").prefix(16)
    }
    static func timestamp() -> String { Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(Date()) }
}

extension String { var nonEmpty: String? { isEmpty ? nil : self } }
