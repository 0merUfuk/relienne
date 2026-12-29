import Foundation

/// What the Library shows, worked out from a board's items. No drawing here, so it can be tested.
public struct Library: Sendable {
    public static let topicOrder = ["Environment", "Tower", "Platform", "Tools", "HUD & UI", "Characters", "Other"]

    public private(set) var all: [String: Record] = [:]
    /// Pictures that some decision is about. They appear through that decision, not twice.
    private var covered: Set<String> = []
    private let live: [Record]
    /// Every picture still on the board, and its versions gathered up.
    public private(set) var pictureRecords: [Record] = []
    private(set) var versionGroups: [String: [Record]] = [:]

    public init(_ records: [Record] = []) {
        live = records.filter { !$0.isArchived }
        all = Dictionary(records.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for d in live where d.type == .decision { covered.formUnion(Self.artIDs(d)) }
        pictureRecords = live.filter { $0.type == .art }
        versionGroups = Dictionary(grouping: pictureRecords, by: versionKey).mapValues { $0.sorted(by: Self.comesFirst) }
    }

    private static func comesFirst(_ a: Record, _ b: Record) -> Bool {
        func rank(_ r: Record) -> Int { r.status == .locked ? 0 : r.status == .chosen ? 1 : r.status == .superseded ? 3 : 2 }
        if rank(a) != rank(b) { return rank(a) < rank(b) }
        let (m, n) = (Search.version(a.title), Search.version(b.title))
        if m != n { return m > n }
        // The full picture rather than its small preview copy.
        if Search.isPreview(a.title) != Search.isPreview(b.title) { return !Search.isPreview(a.title) }
        return a.id < b.id
    }

    public static func artIDs(_ r: Record) -> [String] { r["art"]?.arrayValue?.compactMap(\.stringValue) ?? [] }

    /// The pictures to show for a record: its own file, or the pictures it is about.
    public func pictures(of r: Record) -> [Record] {
        if r.type == .art { return [r] }
        return Self.artIDs(r).compactMap { all[$0] }.filter { !$0.isArchived }
    }

    private func matches(_ r: Record, topic: String?, search: String) -> Bool {
        if let topic, (r.topic ?? "Other") != topic { return false }
        return Search.matches(r, Search.words(search))
    }

    /// Locked and chosen: every decision, plus decided pictures that no decision mentions.
    /// Locked comes first, then the newest.
    public func decided(topic: String? = nil, search: String = "") -> [Record] {
        live.filter { r in
            guard r.status == .locked || r.status == .chosen else { return false }
            return r.type == .decision || (r.type == .art && !covered.contains(r.id))
        }
        .filter { matches($0, topic: topic, search: search) }
        .sorted { a, b in
            if (a.status == .locked) != (b.status == .locked) { return a.status == .locked }
            let (x, y) = (day(a), day(b))
            if x != y { return x > y }
            let (m, n) = (number(a), number(b))
            return m != n ? m > n : a.title.localizedStandardCompare(b.title) == .orderedAscending
        }
    }

    /// Pictures nobody has chosen, and decisions that were taken back to candidates.
    public func candidates(topic: String? = nil, search: String = "") -> [Record] {
        live.filter { ($0.type == .art || $0.type == .decision) && $0.status == .candidate && matches($0, topic: topic, search: search) }
            .sorted { number($0) != number($1) ? number($0) > number($1) : $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// Rounds, newest first. A search also matches a round's pictures.
    public func rounds(topic: String? = nil, search: String = "") -> [Record] {
        live.filter { r in
            guard r.type == .iteration else { return false }
            if matches(r, topic: topic, search: search) { return true }
            let words = Search.words(search)
            return !words.isEmpty && (topic == nil || r.topic == topic) && pictures(of: r).contains { Search.matches($0, words) }
        }
        .sorted { number($0) > number($1) }
    }

    /// The round a record belongs to: its own, or that of the first picture it is about.
    public func round(of id: String) -> String? {
        guard let r = all[id] else { return nil }
        if r.type == .iteration { return r.id }
        return r["iteration"]?.stringValue ?? pictures(of: r).first?["iteration"]?.stringValue
    }

    /// What should be selected when only `visible` things are on screen: the same thing if it's there,
    /// else the decision that shows the selected picture, else the first thing.
    public func selection(keeping current: String?, among visible: [String]) -> String? {
        guard let current else { return visible.first }
        if visible.contains(current) { return current }
        // From a decision into a list of pictures: land on a picture it chose.
        let chosen = Set(all[current].map(Self.artIDs) ?? [])
        if let own = visible.first(where: chosen.contains) { return own }
        if let holder = visible.first(where: { all[$0].map { Self.artIDs($0).contains(current) } ?? false }) { return holder }
        return visible.first
    }

    /// Topics that have anything, in a fixed order, with how many decisions each has.
    public func topics() -> [(name: String, decided: Int)] {
        let decidedCounts = Dictionary(grouping: decided(), by: { $0.topic ?? "Other" }).mapValues(\.count)
        let present = Set(live.filter { $0.type != .note && $0.type != .need }.map { $0.topic ?? "Other" })
        let ordered = Self.topicOrder.filter(present.contains) + present.subtracting(Self.topicOrder).sorted()
        return ordered.map { ($0, decidedCounts[$0] ?? 0) }
    }

    /// Questions open at least this many full days are flagged as stale.
    public static let staleNeedDays = 3

    /// What sessions are waiting on you for, oldest first: the longest wait is on top.
    public func needs() -> [Record] {
        live.filter { $0.type == .need }.sorted { ($0["created"]?.stringValue ?? "", $0.id) < ($1["created"]?.stringValue ?? "", $1.id) }
    }

    /// How many full days an item has been open, from its `created` timestamp.
    public static func ageDays(of item: Record, now: Date = Date()) -> Int? {
        guard let raw = item["created"]?.stringValue, let created = parseISO8601(raw) else { return nil }
        return max(0, Int(now.timeIntervalSince(created) / 86_400))
    }

    public static func isStaleNeed(_ need: Record, now: Date = Date()) -> Bool {
        guard need.type == .need, !need.isArchived, let days = ageDays(of: need, now: now) else { return false }
        return days >= staleNeedDays
    }

    public func staleNeeds(now: Date = Date()) -> [Record] {
        needs().filter { Self.isStaleNeed($0, now: now) }
    }

    public static func parseISO8601(_ raw: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFraction.date(from: raw) { return d }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: raw)
    }

    public func count(_ status: Status) -> Int { decided().filter { $0.status == status }.count }

    /// The day the owner decided; older records may only have the day they were made.
    public func day(_ r: Record) -> String {
        r["decidedOn"]?.stringValue ?? r["date"]?.stringValue ?? String((r["decision"]?.objectValue?["at"]?.stringValue ?? "").prefix(10))
    }

    public func number(_ r: Record) -> Int {
        let it = r["iteration"]?.stringValue ?? pictures(of: r).first?["iteration"]?.stringValue ?? ""
        return Int(it.dropFirst(5)) ?? -1
    }
}

extension Workspace {
    /// The saved preview of a picture. The path is built from the fingerprint, never taken from stored text.
    public func thumbnailURL(of art: Record) -> URL? {
        guard let fp = art["files"]?.arrayValue?.first?.objectValue?["fingerprint"]?.stringValue, Schema.isValidFingerprint(fp) else { return nil }
        return url.appendingPathComponent("thumbs/\(fp).jpg")
    }

    /// A quick look at whether any remembered place still has a file. `original(of:)` also checks it's the same picture.
    public func originalLooksPresent(_ art: Record) -> Bool {
        (art["files"]?.arrayValue?.first?.objectValue?["paths"]?.arrayValue ?? []).contains {
            $0.stringValue.map { FileManager.default.fileExists(atPath: $0) } ?? false
        }
    }
}
