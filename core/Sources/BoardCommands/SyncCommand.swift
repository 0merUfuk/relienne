import BoardCore
import BoardImport

extension Context {
    func sync(_ a: Arguments) throws -> CommandResult {
        try a.allow(["dry-run"], words: 0...0, "sync [--dry-run]")
        let dry = a.has("dry-run")
        let ws = try workspace(a), actor = dry ? Sync.actor : try session(a)
        var report = try Sync.run(ws, by: actor, write: !dry)
        var found = report.pictures, rounds = report.rounds, problems = report.problems
        while report.modelsLeft > 0 {   // models are drawn a few at a time
            report = try Sync.run(ws, by: actor)
            if report.pictures.isEmpty && report.problems.isEmpty { break }
            found += report.pictures; rounds += report.rounds; problems += report.problems
        }
        var lines = found.map { "\($0.round)/\($0.name)\($0.id.map { "  \($0)" } ?? "")" }
        func count(_ n: Int, _ word: String) -> String { "\(n) new \(word)\(n == 1 ? "" : "s")" }
        var parts = [count(found.filter { $0.media == .picture }.count, "picture")]
        for (media, word) in [(Media.video, "video"), (.model, "3D model")] {
            let n = found.filter { $0.media == media }.count
            if n > 0 { parts.append(count(n, word)) }
        }
        parts.append(count(rounds, "round"))
        lines.append(parts.joined(separator: ", ") + (dry ? " (dry run: nothing was changed)" : ""))
        if !report.review.decisions.isEmpty {
            lines.append("\(report.review.decisions.count) new decision\(report.review.decisions.count == 1 ? "" : "s") in the game files, waiting for the owner in the app")
        }
        if report.waiting > 0 { lines.append("\(report.waiting) file\(report.waiting == 1 ? " is" : "s are") still being written; run again shortly") }
        lines += problems
        return CommandResult(output: lines.joined(separator: "\n"), code: problems.isEmpty ? 0 : 1)
    }
}
