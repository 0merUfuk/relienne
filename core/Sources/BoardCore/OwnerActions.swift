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

    /// Closes a Needs You question with either an answer (optionally recorded as a decision) or a "no longer needed" reason.
    /// Checks the revision and rules before creating any decision so a failed close never leaves an orphan decision.
    @discardableResult
    public func resolveNeed(_ id: String, rev: Int, resolution: NeedResolution, decision spec: NeedDecisionSpec? = nil, by actor: Actor) throws -> NeedResolutionResult {
        let current = try item(id)
        guard current.type == .need else { throw CoreError.invalid("\(id) isn't a Needs You item") }
        guard !current.isArchived else { throw CoreError.invalid("\(id) is already closed") }
        guard current.rev == rev else { throw CoreError.stale(id: id, expected: rev, current: current.rev) }

        var needSet: Fields = ["archived": true]
        var ownerSaid: String?
        switch resolution {
        case .answered(let raw):
            let answer = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !answer.isEmpty else { throw CoreError.invalid("closing a question requires an answer or a reason it's no longer needed") }
            needSet["answer"] = .string(answer)
        case .notNeeded(let raw):
            let reason = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !reason.isEmpty else { throw CoreError.invalid("say why this question is no longer needed") }
            guard spec == nil else { throw CoreError.invalid("a question marked no longer needed can't also create a decision") }
            needSet["notNeeded"] = .string(reason)
        }

        var createdDecision: Record?
        if let spec {
            let title = spec.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { throw CoreError.invalid("a decision needs a title") }
            guard spec.status != .superseded else { throw CoreError.invalid("a new decision can't start as superseded") }
            let words = spec.ownerSaid?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
            if actor.role == .session && (spec.status == .locked || spec.status == .chosen) && words == nil {
                throw CoreError.notAllowed("to mark a decision \(spec.status.rawValue), quote the owner's own words (--owner-said). Never invent them.")
            }
            for artID in spec.art where try item(artID).type != .art {
                throw CoreError.invalid("\(artID) isn't a picture")
            }
            var dFields: Fields = ["status": .string(spec.status.rawValue), "fromNeed": .string(id)]
            if let topic = spec.topic?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? current.topic {
                dFields["topic"] = .string(topic)
            }
            if !spec.art.isEmpty { dFields["art"] = .array(spec.art.map { .string($0) }) }
            if let page = spec.page?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? current["page"]?.stringValue {
                dFields["page"] = .string(page)
            }
            if spec.status == .locked || spec.status == .chosen {
                dFields["decidedOn"] = .string(Self.today())
                if let words { dFields["quote"] = .string(words) }
            }
            createdDecision = try addItem(.decision, title: title, fields: dFields, by: actor, ownerSaid: words)
            needSet["decisionId"] = .string(createdDecision!.id)
            ownerSaid = words
        }

        let closed = try update(id, rev: rev, set: needSet, by: actor, ownerSaid: ownerSaid, action: "resolve need")
        return NeedResolutionResult(need: closed, decision: createdDecision)
    }
}

public enum NeedResolution: Sendable, Equatable {
    case answered(String)
    case notNeeded(String)
}

public struct NeedDecisionSpec: Sendable, Equatable {
    public var title: String
    public var status: Status
    public var topic: String?
    public var art: [String]
    public var page: String?
    public var ownerSaid: String?

    public init(title: String, status: Status = .candidate, topic: String? = nil, art: [String] = [], page: String? = nil, ownerSaid: String? = nil) {
        self.title = title; self.status = status; self.topic = topic; self.art = art; self.page = page; self.ownerSaid = ownerSaid
    }
}

public struct NeedResolutionResult: Sendable, Equatable {
    public var need: Record
    public var decision: Record?
}
