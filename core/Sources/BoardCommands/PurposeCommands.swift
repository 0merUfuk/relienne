import BoardCore
import Foundation

extension Context {
    private static let purposeShape = """
    purpose [list] | purpose add <approach> --job <job> [--part p] [--art id,id] [--id id] | purpose put|take <id> --art id,id |
    purpose edit <id> --if-rev n [--title t] [--job j] [--part p] | purpose confirm <id> --if-rev n --owner-said words |
    purpose archive <id> --if-rev n | purpose jobs <job>…
    """

    func purpose(_ a: Arguments) throws -> CommandResult {
        let shape = Self.purposeShape
        let verb = a.words.first ?? "list"
        func ids() throws -> [String] {
            guard let list = a["art"] else { throw Failure.usage("say which pictures with --art id,id") }
            return list.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        func line(_ r: Record) -> String {
            "\(r.id)  rev \(r.rev)  [\(r.status == .chosen ? "confirmed" : "suggested")]  \(PurposeTree.job(r) ?? "?") → \(PurposeTree.part(r)) → \(r.title)  (\(Library.artIDs(r).count) files)"
        }
        func done(_ r: Record, _ word: String) -> CommandResult { said(a, "\(word): \(line(r))", ["purpose": .object(r.fields)]) }

        switch verb {
        case "list":
            try a.allow([], words: 0...1, shape)
            let ws = try workspace(a)
            let library = Library(try ws.find(Query(includeArchived: true)))
            let tree = PurposeTree(ws.purposes(), jobOrder: try ws.settings().jobs, library: library)
            if a.has("json") {
                return CommandResult(output: Command.json(["jobs": .array(tree.jobs.map { .string($0) }),
                    "approaches": .array(tree.approaches.map { .object($0.fields) }), "unsorted": .int(tree.unsorted().count)]))
            }
            var lines: [String] = []
            for job in tree.jobs {
                lines.append(job)
                for part in tree.parts(of: job) {
                    lines.append("  \(part)")
                    for r in tree.approaches(job: job, part: part) { lines.append("    \(r.title)  (\(tree.pictures(of: r).count))  \(r.id)  rev \(r.rev)\(r.status == .chosen ? "  confirmed" : "")") }
                }
            }
            lines.append("not sorted yet: \(tree.unsorted().count) pictures")
            return CommandResult(output: lines.joined(separator: "\n"))
        case "add":
            try a.allow(["job", "part", "art", "id"], words: 2...2, shape)
            guard let job = a["job"] else { throw Failure.usage("say which job with --job") }
            let art = a["art"] == nil ? [] : try ids()
            let who = try session(a)
            return done(try workspace(a).addPurpose(a.words[1], job: job, topic: a["part"], art: art, id: a["id"], by: who), "suggested")
        case "put", "take":
            try a.allow(["art", "owner-said"], words: 2...2, shape)
            let art = try ids(), who = try session(a), ws = try workspace(a)
            let changed = try ws.setPictures(a.words[1], add: verb == "put" ? art : [], remove: verb == "take" ? art : [], by: who, ownerSaid: a["owner-said"])
            return done(try changed ?? ws.purpose(a.words[1]), changed == nil ? "already so" : "changed")
        case "edit":
            try a.allow(["if-rev", "title", "job", "part", "owner-said"], words: 2...2, shape)
            var set: Fields = [:]
            for (option, field) in [("title", "title"), ("job", "job"), ("part", "topic")] {
                if let v = a[option]?.trimmingCharacters(in: .whitespacesAndNewlines) {
                    guard !v.isEmpty else { throw Failure.usage("--\(option) is empty") }
                    set[field] = .string(v)
                }
            }
            guard !set.isEmpty else { throw Failure.usage("nothing to change. Usage: canvas \(shape)") }
            let rev = try a.revision(), who = try session(a)
            return done(try workspace(a).updatePurpose(a.words[1], rev: rev, set: set, by: who, ownerSaid: a["owner-said"]), "changed")
        case "confirm":
            try a.allow(["if-rev", "owner-said"], words: 2...2, shape)
            guard let words = a["owner-said"], !words.trimmingCharacters(in: .whitespaces).isEmpty else {
                throw Failure.refused("to confirm an approach, quote the owner's own words with --owner-said. Never invent them.")
            }
            let rev = try a.revision(), who = try session(a)
            return done(try workspace(a).updatePurpose(a.words[1], rev: rev, set: ["status": "chosen"], by: who, ownerSaid: words, action: "confirm approach"), "confirmed")
        case "archive":
            try a.allow(["if-rev", "owner-said"], words: 2...2, shape)
            let rev = try a.revision(), who = try session(a)
            return done(try workspace(a).updatePurpose(a.words[1], rev: rev, set: ["archived": true], by: who, ownerSaid: a["owner-said"], action: "archive approach"), "put away")
        case "jobs":
            try a.allow([], words: 2...20, shape)
            _ = try session(a)
            let jobs = Array(a.words.dropFirst())
            try workspace(a).setJobs(jobs)
            return said(a, "jobs, in order: \(jobs.joined(separator: ", "))", ["jobs": .array(jobs.map { .string($0) })])
        default: throw Failure.usage("usage: canvas \(shape)")
        }
    }
}
