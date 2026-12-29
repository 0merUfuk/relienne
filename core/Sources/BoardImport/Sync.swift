import BoardCore
import Foundation

public struct PendingDecision: Sendable, Codable, Equatable, Identifiable {
    public var id: String
    public var title: String
    public var date: String?
    public var status: String
    public var topic: String
    public var sourceFile: String
    public var doubt: String?
}

public struct PendingSummary: Sendable, Codable, Equatable {
    public var pictures: Int
    public var videos: Int
    public var models: Int
    public var rounds: Int
    public var decisions: Int
    public var waitingFiles: Int
    public var decisionItems: [PendingDecision]

    public init(pictures: Int = 0, videos: Int = 0, models: Int = 0, rounds: Int = 0, decisions: Int = 0, waitingFiles: Int = 0, decisionItems: [PendingDecision] = []) {
        self.pictures = pictures; self.videos = videos; self.models = models; self.rounds = rounds
        self.decisions = decisions; self.waitingFiles = waitingFiles; self.decisionItems = decisionItems
    }

    public var hasWaiting: Bool { pictures > 0 || videos > 0 || models > 0 || rounds > 0 || decisions > 0 || waitingFiles > 0 }
}

public struct SyncStatus: Sendable, Equatable {
    public var lastSyncedAt: Date?
    public var lastSyncedISO: String?
    public var fromFileDate: Bool
    public var pending: PendingSummary?

    public func ageSeconds(now: Date = Date()) -> TimeInterval? {
        lastSyncedAt.map { max(0, now.timeIntervalSince($0)) }
    }
    public func ageDays(now: Date = Date()) -> Int? {
        ageSeconds(now: now).map { Int($0 / 86_400) }
    }
    public func ageMinutes(now: Date = Date()) -> Int? {
        ageSeconds(now: now).map { Int($0 / 60) }
    }
    /// Stale when never synced or last synced at least 24 hours ago.
    public func isStale(now: Date = Date(), thresholdSeconds: TimeInterval = 86_400) -> Bool {
        guard let age = ageSeconds(now: now) else { return true }
        return age >= thresholdSeconds
    }
    /// Short human-readable label like "2026-12-25 (3d ago)" or "today (12m ago)".
    public func ageLabel(now: Date = Date()) -> String {
        guard let date = lastSyncedAt, let seconds = ageSeconds(now: now) else { return "never" }
        let day = String(Date.ISO8601FormatStyle(timeZone: .current).format(date).prefix(10))
        if seconds < 60 { return "\(day) (just now)" }
        let mins = Int(seconds / 60)
        if mins < 60 { return "\(day) (\(mins)m ago)" }
        let hours = Int(seconds / 3_600)
        if hours < 48 { return "\(day) (\(hours)h ago)" }
        return "\(day) (\(Int(seconds / 86_400))d ago)"
    }
}

struct SyncState: Codable, Equatable {
    struct File: Codable, Equatable { var size: Int; var changed: Double; var fingerprint: String }
    /// Fingerprints by path, so an unchanged file is not read again.
    var files: [String: File] = [:]
    /// Pictures the owner left out at import.
    var leftOut: Set<String> = []
    /// Decisions already shown to the owner, taken or not.
    var seen: Set<String> = []
    var baselined = false
    /// Videos and models no still could be made of. Not tried again until the file changes.
    var unreadable: Set<String>?
    /// ISO 8601 timestamp of the last completed write sync.
    var lastSyncedAt: String?
    /// Lightweight summary of items still waiting after the last sync, for fast read-only search output.
    var pending: PendingSummary?

    static func load(_ ws: Workspace) -> SyncState { ws.syncState().flatMap { try? JSONDecoder().decode(Self.self, from: $0) } ?? SyncState() }
    func save(_ ws: Workspace) throws {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        try ws.saveSyncState(encoder.encode(self))
    }
}

public struct SyncReport: Sendable {
    public struct Picture: Sendable, Equatable {
        public let round: String; public let name: String; public let id: String?
        public var media: Media { Media(fileExtension: (name as NSString).pathExtension) ?? .picture }
    }
    public var pictures: [Picture] = []
    public var rounds = 0
    /// Decisions new in the game files, waiting for the owner. `iterations` are there to show their pictures.
    public var review: ImportPlan
    /// Files that look half written; look again shortly.
    public var waiting = 0
    /// 3D models still to be drawn; a few are done on each look, so run again.
    public var modelsLeft = 0
    public var problems: [String] = []
    /// The folders that hold pictures, to be watched.
    public var folders: [URL] { review.sources.map(\.genContents) }
}

/// Keeps a board up to date with its game folders. It only adds: nothing on the board is changed or removed,
/// and a decision is never recorded without the owner.
public enum Sync {
    public static let actor = Actor.session("game folders")

    /// Reads sync freshness and cached waiting counts without touching or scanning game folders.
    public static func status(_ ws: Workspace) -> SyncStatus {
        let state = SyncState.load(ws)
        if let raw = state.lastSyncedAt, let date = Library.parseISO8601(raw) {
            return SyncStatus(lastSyncedAt: date, lastSyncedISO: raw, fromFileDate: false, pending: state.pending)
        }
        let fileURL = ws.url.appendingPathComponent(".sync/state.json")
        if let mod = (try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate {
            let iso = Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(mod)
            return SyncStatus(lastSyncedAt: mod, lastSyncedISO: iso, fromFileDate: true, pending: state.pending)
        }
        return SyncStatus(lastSyncedAt: nil, lastSyncedISO: nil, fromFileDate: false, pending: state.pending)
    }

    public static func run(_ ws: Workspace, by actor: Actor = Sync.actor, write: Bool = true, settle: TimeInterval = 3,
                           blender: Blender? = .installed(), models: Int = 6, everything: Bool = false) throws -> SyncReport {
        let settings = try ws.settings()
        // A paused game is left alone, unless the owner asks to go through its old files.
        guard settings.watching || everything else { return SyncReport(review: ImportPlan(sources: [], iterations: [], decisions: [], placeholders: 0)) }
        let sources = settings.sourceRoots.flatMap { root -> [GameSource] in
            let all = Scanner.sources(forGame: URL(fileURLWithPath: root))
            if settings.sessionBranches { return all }
            let main = URL(fileURLWithPath: root).standardizedFileURL.resolvingSymlinksInPath().path
            return all.filter { $0.genContents.deletingLastPathComponent().resolvingSymlinksInPath().path == main }
        }
        var state = SyncState.load(ws)
        var files: [String: SyncState.File] = [:]
        var waiting = 0
        let plan = try Scanner.scan(sources) { file in
            guard let v = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
                  let size = v.fileSize, let changed = v.contentModificationDate?.timeIntervalSince1970 else { return .later }
            if let known = state.files[file.path], known.size == size, known.changed == changed {
                files[file.path] = known; return .picture(known.fingerprint)
            }
            if Scanner.isPlaceholder(file) { return .placeholder }
            if size == 0 || Date().timeIntervalSince1970 - changed < settle { waiting += 1; return .later }
            guard let fp = try? Workspace.fingerprint(of: file) else { return .later }
            files[file.path] = .init(size: size, changed: changed, fingerprint: fp)
            return .picture(fp)
        }
        state.files = files

        let items = try ws.find(Query(includeArchived: true))
        var onBoard = byFingerprint(items)
        var report = SyncReport(review: plan, waiting: waiting)
        let rounds = Dictionary(items.filter { $0.type == .iteration }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var counted = Set<String>()

        // Drawing a model takes seconds: a few on each look, the newest rounds first.
        var toDraw: [String] = []
        for picture in plan.iterations.flatMap(\.pictures) where picture.media == .model {
            let fp = picture.fingerprint
            if onBoard[fp] == nil && !state.leftOut.contains(fp) && !(state.unreadable ?? []).contains(fp) && !toDraw.contains(fp) { toDraw.append(fp) }
        }
        let drawNow = Set(toDraw.prefix(blender == nil || models <= 0 ? 0 : models))
        if write { report.modelsLeft = toDraw.count - drawNow.count }
        if write && blender == nil && models > 0 && !toDraw.isEmpty { report.problems.append("Blender isn't installed, so 3D models aren't shown") }

        for round in plan.iterations.reversed() {   // oldest first
            let topic = rounds[round.id]?["topic"]?.stringValue ?? round.topic
            for picture in round.pictures {
                guard let file = picture.urls.first else { continue }
                if let record = onBoard[picture.fingerprint] {
                    // Its remembered originals are gone (a session's copy was removed): note where it is now.
                    if write && !ws.originalLooksPresent(record) { _ = try? ws.addArt(file, by: actor) }
                    continue
                }
                if state.leftOut.contains(picture.fingerprint) || (state.unreadable ?? []).contains(picture.fingerprint) { continue }
                if write && picture.media == .model && !drawNow.contains(picture.fingerprint) { continue }
                if !counted.insert(picture.fingerprint).inserted { continue }
                guard write else { report.pictures.append(.init(round: round.id, name: picture.name, id: nil)); continue }
                do {
                    let added = try ws.addArt(file, title: Importer.title(forFile: picture.name), topic: topic, iteration: round.id, blender: blender, by: actor)
                    onBoard[picture.fingerprint] = added
                    report.pictures.append(.init(round: round.id, name: picture.name, id: added.id))
                } catch {
                    report.problems.append("\(round.id)/\(picture.name): \(error)")
                    if picture.media != .picture { state.unreadable = (state.unreadable ?? []).union([picture.fingerprint]) }
                }
            }
            let ids = round.pictures.compactMap { onBoard[$0.fingerprint]?.id }
            if let existing = rounds[round.id] {
                let listed = existing["art"]?.arrayValue ?? []
                let missing = ids.map { JSONValue.string($0) }.filter { !listed.contains($0) }
                if write && !missing.isEmpty {
                    do { _ = try ws.update(round.id, rev: existing.rev, set: ["art": .array(listed + missing)], by: actor, action: "added to round") }
                    catch CoreError.stale {} catch { report.problems.append("\(round.id): \(error)") }
                }
            } else if !ids.isEmpty || !write && round.pictures.contains(where: { counted.contains($0.fingerprint) }) {
                report.rounds += 1
                guard write else { continue }
                var fields: Fields = ["topic": .string(topic), "iteration": .string(round.id), "art": .array(ids.map { .string($0) })]
                if let d = round.date { fields["date"] = .string(d) }
                if let n = round.notes { fields["text"] = .string(n) }
                do { try ws.addItem(.iteration, title: round.title, id: round.id, fields: fields, by: actor) }
                catch CoreError.alreadyExists { report.rounds -= 1 } catch { report.problems.append("\(round.id): \(error)") }
            }
        }

        // A board made before this existed: what was decided before it was made has already been looked at.
        if !state.baselined {
            let made = (try? ws.activity())?.first.map { String($0.at.prefix(10)) } ?? ""
            state.seen.formUnion(plan.decisions.filter { ($0.date ?? "") < made }.map(\.id))
            state.baselined = true
        }
        let recorded = Set(items.filter { $0.type == .decision }.map(\.id))
        report.review.decisions = plan.decisions.filter { !recorded.contains($0.id) && (everything || !state.seen.contains($0.id)) }
        if write {
            state.lastSyncedAt = Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(Date())
            state.pending = PendingSummary(
                pictures: 0,
                videos: 0,
                models: report.modelsLeft,
                rounds: 0,
                decisions: report.review.decisions.count,
                waitingFiles: report.waiting,
                decisionItems: report.review.decisions.map {
                    PendingDecision(id: $0.id, title: $0.title, date: $0.date, status: $0.status.rawValue, topic: $0.topic, sourceFile: $0.sourceFile, doubt: $0.doubt)
                }
            )
            try state.save(ws)
        }
        return report
    }

    /// The owner looked at a group or full review of new decisions: record the ticked ones and don't offer any in `decisions` again.
    public static func decide(_ decisions: [DecisionPlan], ticked: [String: Status], in ws: Workspace) throws -> ImportReport {
        var report = ImportReport()
        let art = byFingerprint(try ws.find(Query(includeArchived: true)))
        for plan in decisions.reversed() {
            guard let status = ticked[plan.id] else { continue }
            Importer.record(plan, status: status, art: plan.picks.compactMap { art[$0]?.id }, to: ws, report: &report)
        }
        var state = SyncState.load(ws)
        let handled = Set(decisions.map(\.id))
        state.seen.formUnion(handled)
        if var pending = state.pending {
            pending.decisionItems.removeAll { handled.contains($0.id) }
            pending.decisions = pending.decisionItems.count
            state.pending = pending
        }
        try state.save(ws)
        return report
    }

    /// The owner looked at new decisions: record the ticked ones and don't offer any of them again.
    public static func decide(_ review: ImportPlan, ticked: [String: Status], in ws: Workspace) throws -> ImportReport {
        try decide(review.decisions, ticked: ticked, in: ws)
    }

    static func remember(_ plan: ImportPlan, imported: [IterationPlan], in ws: Workspace) {
        var state = SyncState.load(ws)
        state.seen.formUnion(plan.decisions.map(\.id))
        let taken = Set(imported.flatMap { $0.pictures.map(\.fingerprint) })
        state.leftOut.formUnion(plan.iterations.flatMap { $0.pictures.map(\.fingerprint) }.filter { !taken.contains($0) })
        state.baselined = true
        try? state.save(ws)
    }

    private static func byFingerprint(_ items: [Record]) -> [String: Record] {
        var found: [String: Record] = [:]
        for record in items where record.type == .art {
            for file in record["files"]?.arrayValue ?? [] {
                if let fp = file.objectValue?["fingerprint"]?.stringValue { found[fp] = record }
            }
        }
        return found
    }
}
