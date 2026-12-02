import Foundation

extension Workspace {
    /// Today's date as the board writes it: YYYY-MM-DD, in the local time zone.
    public static func today() -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    /// Records a decision: the new status, the day, and the words behind it when given. Locking keeps a protected copy.
    /// A session still can't do this without the owner's words, because they go through the same rule as any change.
    @discardableResult
    public func decide(_ id: String, rev: Int, to status: Status, why: String? = nil, by actor: Actor = .owner) throws -> Record {
        let words = why?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
        var set: Fields = ["status": .string(status.rawValue)]
        if status == .locked || status == .chosen { set["decidedOn"] = .string(Self.today()) }
        if let words { set["quote"] = .string(words) }
        return try update(id, rev: rev, set: set, by: actor, ownerSaid: words, action: "mark \(status.rawValue)")
    }

    /// Puts `id` aside in favour of `other`: it is marked replaced and a "replaces" line records which one took over.
    @discardableResult
    public func replace(_ id: String, rev: Int, with other: String, by actor: Actor = .owner) throws -> (item: Record, link: Record) {
        guard id != other else { throw CoreError.invalid("a thing can't replace itself") }
        guard !(try item(other)).isArchived else { throw CoreError.invalid("\(other) is archived") }
        let replaced = try decide(id, rev: rev, to: .superseded, by: actor)
        return (replaced, try link(other, id, label: "replaces", by: actor))
    }

    /// The activity entry that made `path` what it is at `rev`. Undo takes it.
    public func entryID(path: String, rev: Int) -> String? {
        ((try? activity()) ?? []).last { $0.path == path && $0.toRev == rev }?.entry
    }
}
