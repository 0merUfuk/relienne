import BoardCore
import BoardImport

extension Context {
    func sync(_ a: Arguments) throws -> CommandResult {
        try a.allow(["dry-run"], words: 0...0, "sync [--dry-run]")
        let dry = a.has("dry-run")
        let report = try Sync.run(try workspace(a), by: dry ? Sync.actor : try session(a), write: !dry)
        var lines = report.pictures.map { "\($0.round)/\($0.name)\($0.id.map { "  \($0)" } ?? "")" }
        lines.append("\(report.pictures.count) new picture\(report.pictures.count == 1 ? "" : "s"), \(report.rounds) new round\(report.rounds == 1 ? "" : "s")\(dry ? " (dry run: nothing was changed)" : "")")
        if !report.review.decisions.isEmpty {
            lines.append("\(report.review.decisions.count) new decision\(report.review.decisions.count == 1 ? "" : "s") in the game files, waiting for the owner in the app")
        }
        if report.waiting > 0 { lines.append("\(report.waiting) file\(report.waiting == 1 ? " is" : "s are") still being written; run again shortly") }
        lines += report.problems
        return CommandResult(output: lines.joined(separator: "\n"), code: report.problems.isEmpty ? 0 : 1)
    }
}
