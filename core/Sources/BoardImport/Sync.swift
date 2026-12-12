import BoardCore
import Foundation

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
        let before = state
        var files: [String: SyncState.File] = [:]
        var waiting = 0
        let plan = try Scanner.scan(sources) { file in
            guard let v = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
                  let size = v.fileSize, let changed = v.contentModificationDate?.timeIntervalSince1970 else { return .later }
            if let known = before.files[file.path], known.size == size, known.changed == changed {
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
        let drawNow = Set(toDraw.prefix(blender == nil ? 0 : models))
        if write && blender != nil { report.modelsLeft = toDraw.count - drawNow.count }
        if write && blender == nil && !toDraw.isEmpty { report.problems.append("Blender isn't installed, so 3D models aren't shown") }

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
        if write && state != before { try state.save(ws) }
        return report
    }

    /// The owner looked at new decisions: record the ticked ones and don't offer any of them again.
    public static func decide(_ review: ImportPlan, ticked: [String: Status], in ws: Workspace) throws -> ImportReport {
        var report = ImportReport()
        let art = byFingerprint(try ws.find(Query(includeArchived: true)))
        for plan in review.decisions.reversed() {
            guard let status = ticked[plan.id] else { continue }
            Importer.record(plan, status: status, art: plan.picks.compactMap { art[$0]?.id }, to: ws, report: &report)
        }
        var state = SyncState.load(ws)
        state.seen.formUnion(review.decisions.map(\.id))
        try state.save(ws)
        return report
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
