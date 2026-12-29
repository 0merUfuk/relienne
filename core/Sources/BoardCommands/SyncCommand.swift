import BoardCore
import BoardImport
import Foundation

extension Context {
    func sync(_ a: Arguments) throws -> CommandResult {
        try a.allow(["dry-run", "if-stale", "max-age", "no-models", "quiet"], words: 0...0, "sync [--dry-run] [--if-stale] [--max-age minutes] [--no-models] [--quiet]")
        let dry = a.has("dry-run"), skipModels = a.has("no-models"), quiet = a.has("quiet")
        let maxAgeMinutes = try a.number("max-age") ?? 15
        guard maxAgeMinutes >= 0 else { throw Failure.usage("--max-age needs 0 or more minutes") }
        let ws = try workspace(a)
        let openNeeds = (try? ws.find(Query(type: .need))) ?? []
        let staleNeeds = openNeeds.filter { Library.isStaleNeed($0) }

        if a.has("if-stale") && !dry {
            let info = Sync.status(ws)
            if !info.isStale(thresholdSeconds: maxAgeMinutes * 60) {
                if a.has("json") {
                    return CommandResult(output: Command.json([
                        "skipped": .bool(true),
                        "sync": .object(Self.syncJSON(info)),
                        "staleNeeds": .int(staleNeeds.count),
                    ]))
                }
                if quiet { return CommandResult(output: "") }
                return CommandResult(output: "up to date — \(Self.syncLine(info, openNeeds: openNeeds.count, staleNeeds: staleNeeds.count))")
            }
        }

        let actor = dry ? Sync.actor : try session(a)
        let batchModels = skipModels ? 0 : 6
        var report = try Sync.run(ws, by: actor, write: !dry, models: batchModels)
        var found = report.pictures, rounds = report.rounds, problems = report.problems
        if !dry && !skipModels {
            while report.modelsLeft > 0 {   // models are drawn a few at a time
                let previousLeft = report.modelsLeft
                report = try Sync.run(ws, by: actor, models: batchModels)
                found += report.pictures; rounds += report.rounds; problems += report.problems
                if report.pictures.isEmpty && report.modelsLeft >= previousLeft { break }
            }
        }
        let info = Sync.status(ws)
        let waitingDecisions = report.review.decisions.count
        if a.has("json") {
            return CommandResult(output: Command.json([
                "skipped": .bool(false),
                "dryRun": .bool(dry),
                "pictures": .int(found.filter { $0.media == .picture }.count),
                "videos": .int(found.filter { $0.media == .video }.count),
                "models": .int(found.filter { $0.media == .model }.count),
                "modelsLeft": .int(report.modelsLeft),
                "rounds": .int(rounds),
                "waitingFiles": .int(report.waiting),
                "waitingDecisions": .int(waitingDecisions),
                "staleNeeds": .int(staleNeeds.count),
                "sync": .object(Self.syncJSON(info)),
                "problems": .array(problems.map { .string($0) }),
            ]), code: problems.isEmpty ? 0 : 1)
        }

        var lines: [String] = []
        if !quiet || !found.isEmpty || rounds > 0 {
            lines += found.map { "\($0.round)/\($0.name)\($0.id.map { "  \($0)" } ?? "")" }
            func count(_ n: Int, _ word: String) -> String { "\(n) new \(word)\(n == 1 ? "" : "s")" }
            var parts = [count(found.filter { $0.media == .picture }.count, "picture")]
            for (media, word) in [(Media.video, "video"), (.model, "3D model")] {
                let n = found.filter { $0.media == media }.count
                if n > 0 { parts.append(count(n, word)) }
            }
            parts.append(count(rounds, "round"))
            lines.append(parts.joined(separator: ", ") + (dry ? " (dry run: nothing was changed)" : ""))
        }
        if report.modelsLeft > 0 {
            lines.append("\(report.modelsLeft) 3D model\(report.modelsLeft == 1 ? "" : "s") still waiting to be rendered (run `canvas sync` without --no-models, or open Relienne)")
        }
        if waitingDecisions > 0 {
            lines.append("\(waitingDecisions) new decision\(waitingDecisions == 1 ? "" : "s") in the game files, waiting for the owner in \(Product.name) — mention this to the owner")
        }
        if !staleNeeds.isEmpty {
            lines.append("\(staleNeeds.count) open question\(staleNeeds.count == 1 ? " has" : "s have") been waiting more than \(Library.staleNeedDays) days")
        }
        if report.waiting > 0 { lines.append("\(report.waiting) file\(report.waiting == 1 ? " is" : "s are") still being written; run again shortly") }
        lines += problems
        return CommandResult(output: lines.joined(separator: "\n"), code: problems.isEmpty ? 0 : 1)
    }
}
