import Foundation

/// Finding a picture by what it's for: job → part → approach → pictures.
/// One small file per approach (`purposes/<id>.json`). `candidate` means an agent suggested it;
/// `chosen` means the owner confirmed it.
extension Workspace {
    public func purposes() -> [Record] {
        records(under: "purposes").compactMap { try? readIfPresent($0) }.filter { !$0.isArchived }.sorted { $0.id < $1.id }
    }

    public func purpose(_ id: String) throws -> Record { try read(.purpose(id)) }

    @discardableResult
    public func addPurpose(_ name: String, job: String, topic: String? = nil, art: [String] = [], id: String? = nil, by actor: Actor) throws -> Record {
        let (name, job) = (name.trimmingCharacters(in: .whitespacesAndNewlines), job.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !name.isEmpty, !job.isEmpty else { throw CoreError.invalid("an approach needs a name and a job") }
        let art = try pictureList(art)
        return try write(.purpose(id ?? Self.newID("use")), expect: .new, action: "add approach", by: actor) { _ in
            var f: Fields = ["title": .string(name), "job": .string(job), "status": "candidate", "art": .array(art.map { .string($0) })]
            if let topic { f["topic"] = .string(topic) }
            return f
        }
    }

    /// Renames, moves to another job or part, changes the pictures, confirms or puts away an approach.
    @discardableResult
    public func updatePurpose(_ id: String, rev: Int, set: Fields, by actor: Actor, ownerSaid: String? = nil, action: String = "edit approach") throws -> Record {
        let blocked = Self.reserved.intersection(set.keys)
        guard blocked.isEmpty else { throw CoreError.invalid("these fields can't be set directly: \(blocked.sorted().joined(separator: ", "))") }
        if let list = set["art"]?.arrayValue { _ = try pictureList(list.compactMap(\.stringValue)) }
        return try write(.purpose(id), expect: .rev(rev), action: action, by: actor, ownerSaid: ownerSaid) { old in
            var f = old!.fields
            for (k, v) in set { f[k] = v == .null ? nil : v }
            return f
        }
    }

    /// Adds and removes pictures, keeping the order the others were in.
    @discardableResult
    public func setPictures(_ id: String, add: [String] = [], remove: [String] = [], by actor: Actor, ownerSaid: String? = nil) throws -> Record? {
        let now = try purpose(id)
        var art = Library.artIDs(now).filter { !remove.contains($0) }
        art += add.filter { !art.contains($0) }
        guard art != Library.artIDs(now) else { return nil }
        return try updatePurpose(id, rev: now.rev, set: ["art": .array(art.map { .string($0) })], by: actor, ownerSaid: ownerSaid,
                                 action: add.isEmpty ? "take out of approach" : "put in approach")
    }

    private func pictureList(_ ids: [String]) throws -> [String] {
        var out: [String] = []
        for id in ids where !out.contains(id) {
            guard try item(id).type == .art else { throw CoreError.invalid("\(id) isn't a picture") }
            out.append(id)
        }
        return out
    }
}

/// The levels, worked out from the approaches and the pictures on the board.
public struct PurposeTree: Sendable {
    public let approaches: [Record]
    public let jobs: [String]
    private let library: Library

    public init(_ purposes: [Record] = [], jobOrder: [String] = [], library: Library = Library()) {
        self.library = library
        approaches = purposes.filter { !$0.isArchived }.sorted {
            let order = $0.title.localizedStandardCompare($1.title)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
        let used = Set(approaches.compactMap(Self.job))
        jobs = jobOrder.filter(used.contains) + used.subtracting(jobOrder).sorted()
    }

    public static func job(_ r: Record) -> String? { r["job"]?.stringValue }
    public static func part(_ r: Record) -> String { r.topic ?? "Other" }

    public func parts(of job: String) -> [String] {
        let used = Set(approaches.filter { Self.job($0) == job }.map(Self.part))
        return Library.topicOrder.filter(used.contains) + used.subtracting(Library.topicOrder).sorted()
    }

    public func approaches(job: String, part: String) -> [Record] {
        approaches.filter { Self.job($0) == job && Self.part($0) == part }
    }

    /// The pictures of an approach, one per picture, newest round first.
    public func pictures(of approach: Record) -> [PictureGroup] {
        library.grouped(Library.artIDs(approach).compactMap { library.all[$0] }.filter { !$0.isArchived })
    }

    /// The approaches a picture (or another version of it) sits under: reading from the picture up.
    public func paths(containing art: Record) -> [Record] {
        let ids = Set(library.versions(of: art).map(\.id))
        return approaches.filter { Library.artIDs($0).contains(where: ids.contains) }
    }

    /// Pictures that no approach has yet. Texture files are never expected to have one.
    public func unsorted(topic: String? = nil) -> [PictureGroup] {
        let sorted = Set(approaches.flatMap(Library.artIDs))
        return library.grouped(library.pictureRecords.filter { topic == nil || ($0.topic ?? "Other") == topic })
            .filter { g in !g.versions.contains { sorted.contains($0.id) } && !Search.isTexture(g.main) }
    }

    public func count(job: String, part: String? = nil) -> Int {
        let ids = approaches.filter { Self.job($0) == job && (part == nil || Self.part($0) == part) }.flatMap(Library.artIDs)
        return library.grouped(Set(ids).sorted().compactMap { library.all[$0] }.filter { !$0.isArchived }).count
    }
}
