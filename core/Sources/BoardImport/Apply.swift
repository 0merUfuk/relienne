import BoardCore
import Foundation

public struct ImportChoice: Sendable {
    /// The decisions the owner ticked, with the status they confirmed.
    public var decisions: [String: Status]
    public var includeIterationsBelow: Bool
    /// Rounds numbered below this are "from before the rebuild".
    public var rebuildStartsAt: Int
    public init(decisions: [String: Status], includeIterationsBelow: Bool = true, rebuildStartsAt: Int = 82) {
        self.decisions = decisions; self.includeIterationsBelow = includeIterationsBelow; self.rebuildStartsAt = rebuildStartsAt
    }
}

public struct ImportReport: Sendable, Equatable {
    public var pictures = 0, rounds = 0, decisions = 0
    /// What couldn't be saved, in the owner's words. Everything else was.
    public var problems: [String] = []
}

public enum Importer {
    /// Writes what the owner confirmed. It runs as the owner, because the owner pressed Confirm.
    /// Running it again adds only what's new.
    public static func apply(_ plan: ImportPlan, choice: ImportChoice, to ws: Workspace,
                             progress: (@Sendable (Int, Int) -> Void)? = nil) -> ImportReport {
        var report = ImportReport()
        let ticked = plan.decisions.filter { choice.decisions[$0.id] != nil }
        let needed = Set(ticked.flatMap(\.picks))
        let rounds = plan.iterations.filter { round in
            choice.includeIterationsBelow || round.number < 7 || round.number >= choice.rebuildStartsAt || round.pictures.contains { needed.contains($0.fingerprint) }
        }

        // Pictures first, in parallel: each one is hashed and gets a preview.
        struct Job: Sendable { let picture: PicturePlan; let title: String; let topic: String; let round: String }
        // 3D models take seconds each to draw, so they follow in the background once the board is open.
        var seen = Set<String>()
        let jobs = rounds.flatMap { r in r.pictures.filter { $0.media != .model }.compactMap { p in
            seen.insert(p.fingerprint).inserted ? Job(picture: p, title: title(forFile: p.name), topic: r.topic, round: r.id) : nil
        } }
        let results = Results()
        DispatchQueue.concurrentPerform(iterations: jobs.count) { i in
            let job = jobs[i]
            do {
                var id = ""
                for url in job.picture.urls {   // the same picture in several copies is one item that remembers them all
                    id = try ws.addArt(url, title: job.title, topic: job.topic, iteration: job.round, by: .owner).id
                }
                results.added(job.picture.fingerprint, id)
            } catch { results.failed("\(job.round)/\(job.picture.name): \(error)") }
            progress?(results.done, jobs.count)
        }
        let artID = results.ids
        report.pictures = artID.count
        report.problems = results.problems

        for round in rounds where !round.pictures.allSatisfy({ $0.media == .model }) {
            var fields: Fields = ["topic": .string(round.topic), "iteration": .string(round.id),
                                  "art": .array(round.pictures.compactMap { artID[$0.fingerprint] }.map { .string($0) })]
            if let d = round.date { fields["date"] = .string(d) }
            if let n = round.notes { fields["text"] = .string(n) }
            do { try ws.addItem(.iteration, title: round.title, id: round.id, fields: fields, by: .owner); report.rounds += 1 }
            catch CoreError.alreadyExists {} catch { report.problems.append("\(round.id): \(error)") }
        }

        // Oldest first, so the board's history reads in the order things were decided.
        for plan in ticked.reversed() {
            record(plan, status: choice.decisions[plan.id]!, art: plan.picks.compactMap { artID[$0] }, to: ws, report: &report)
        }
        // Later looks at the game folders must not offer again what was just shown, or bring back what was left out.
        Sync.remember(plan, imported: rounds, in: ws)
        return report
    }

    /// One decision the owner confirmed, with the pictures it names.
    static func record(_ plan: DecisionPlan, status: Status, art: [String], to ws: Workspace, report: inout ImportReport) {
        var fields: Fields = ["topic": .string(plan.topic), "status": .string(status.rawValue), "art": .array(art.map { .string($0) }),
                              "source": ["file": .string(plan.sourceFile), "line": .int(plan.sourceLine), "text": .string(plan.text)]]
        if let v = plan.date { fields["decidedOn"] = .string(v) }
        if let v = plan.quote { fields["quote"] = .string(v) }
        if let v = plan.page { fields["page"] = .string(v) }
        if let v = plan.iteration { fields["iteration"] = .string(v) }
        do { try ws.addItem(.decision, title: plan.title, id: plan.id, fields: fields, by: .owner); report.decisions += 1 }
        catch CoreError.alreadyExists { return }
        catch { report.problems.append("\(plan.title): \(error)"); return }
        // The pictures a decision names carry its status too. A locked picture is never downgraded.
        for id in art {
            do {
                let current = try ws.item(id)
                if current.status != .locked && current.status != status { try ws.setStatus(id, rev: current.rev, to: status, by: .owner) }
            } catch { report.problems.append("\(plan.title): \(error)") }
        }
    }

    /// "03-washer-tiers--v2.png" → "Washer tiers v2"; "N1-noon-sea.png" → "N1 noon sea"
    public static func title(forFile name: String) -> String {
        var s = (name as NSString).deletingPathExtension
        let version = s.range(of: #"--v\d+$"#, options: .regularExpression).map { r -> String in
            let v = String(s[r].dropFirst(2)); s.removeSubrange(r); return " " + v
        } ?? ""
        s = s.replacingOccurrences(of: #"^\d+[-_]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[-_]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        if s.isEmpty { s = (name as NSString).deletingPathExtension }
        return s.prefix(1).uppercased() + s.dropFirst() + version
    }

    private final class Results: @unchecked Sendable {
        private let lock = NSLock()
        private var _ids: [String: String] = [:], _problems: [String] = [], _done = 0
        var ids: [String: String] { lock.withLock { _ids } }
        var problems: [String] { lock.withLock { _problems.sorted() } }
        var done: Int { lock.withLock { _done } }
        func added(_ fingerprint: String, _ id: String) { lock.withLock { _ids[fingerprint] = id; _done += 1 } }
        func failed(_ message: String) { lock.withLock { _problems.append(message); _done += 1 } }
    }
}
