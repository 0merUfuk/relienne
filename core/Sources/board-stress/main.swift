// Repeats the storage experiments against the real core, using separate processes (like separate agent sessions).
//   swift run -c release board-stress            all stress tests, in temporary folders
//   swift run board-stress sample <board> <gen-contents>   a small real board (Sample.swift)
//   swift run board-stress schema                prints the JSON Schema
import BoardCore
import BoardImport
import Foundation

let args = Array(CommandLine.arguments.dropFirst())
nonisolated let me = Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])

func tempBoard(_ name: String) throws -> Workspace {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("board-stress-\(UUID().uuidString)")
    return try Workspace.create(at: root.appendingPathComponent("\(name).\(Product.packageExtension)"), game: "Stress")
}

func spawn(_ arguments: [String]) throws -> (Process, Pipe) {
    let p = Process(), out = Pipe()
    p.executableURL = me; p.arguments = arguments; p.standardOutput = out
    try p.run(); return (p, out)
}

if args.first == "sample", args.count == 3 {
    try makeSample(at: URL(fileURLWithPath: args[1]), genContents: URL(fileURLWithPath: args[2]))
    let ws = try Workspace.open(at: URL(fileURLWithPath: args[1]))
    print("items \(try ws.find().count), locked \(try ws.find(Query(status: .locked)).count), cards on Look \(ws.cards(on: "look").count), activity \(try ws.activity().count)")
    let problems = try ws.check(); print("health check: \(problems.count) problems"); problems.forEach { print($0) }
    exit(0)
}
if args.first == "preview", args.count >= 2 {     // reads only: shows what an import would offer
    let plan = try Scanner.scan(Scanner.sources(forGame: URL(fileURLWithPath: args[1])))
    print("copies read: \(plan.sources.map(\.label).joined(separator: " | "))")
    print("placeholder files skipped \(plan.placeholders), decisions starting ticked \(plan.decisions.filter(\.startsTicked).count)")
    print("rounds \(plan.iterations.count), different pictures \(plan.pictureCount), left out (subfolders) \(plan.iterations.reduce(0) { $0 + $1.skippedInSubfolders })")
    let clear = plan.decisions.filter(\.isClear), doubtful = plan.decisions.filter { !$0.isClear }
    print("decisions: clear \(clear.count) (with pictures \(clear.filter { !$0.picks.isEmpty }.count)), needs your eye \(doubtful.count)")
    for (why, list) in Dictionary(grouping: doubtful, by: { $0.doubt!.replacingOccurrences(of: #""[^"]+""#, with: "…", options: .regularExpression).replacingOccurrences(of: #"iter-\d+"#, with: "iter-N", options: .regularExpression) }).sorted(by: { $0.value.count > $1.value.count }) { print("   \(list.count)  \(why)") }
    if args.contains("--list") {
        for d in plan.decisions where d.sourceFile.hasPrefix("iter") {
            let names = d.picks.compactMap { fp in plan.iterations.flatMap(\.pictures).first { $0.fingerprint == fp }?.name }
            print("\(d.isClear ? "CLEAR" : "eye  ") \(d.iteration!) \(d.status.rawValue) picks=[\(names.joined(separator: ", "))]\(d.doubt.map { " — " + $0 } ?? "")\n      \(d.text.prefix(210))")
        }
        print("--- clear log entries")
        for d in clear where d.sourceFile.hasPrefix("direction") { print("  \(d.date ?? "?") \(d.status.rawValue) [\(d.topic)] \(d.title.prefix(80))") }
        print("--- topics: " + Dictionary(grouping: plan.iterations, by: \.topic).map { "\($0.key) \($0.value.count)" }.sorted().joined(separator: ", "))
        for r in plan.iterations.prefix(26) { print("  \(r.id) [\(r.topic)] \(r.date ?? "no date") \(r.title.prefix(74)) (\(r.pictures.count))") }
    }
    exit(0)
}
if args.first == "import", args.count == 3 {   // the app's own import, into a NEW test board
    let game = URL(fileURLWithPath: args[1]), board = URL(fileURLWithPath: args[2])
    var plan: ImportPlan!
    let scanStart = Date(); plan = try Scanner.scan(Scanner.sources(forGame: game)); print("scan \(String(format: "%.1f", Date().timeIntervalSince(scanStart))) s")
    let ticked = Dictionary(uniqueKeysWithValues: plan.decisions.filter(\.startsTicked).map { ($0.id, $0.status) })
    let ws = try Workspace.create(at: board, game: "Skyscraper Cleaners", sourceRoots: [game.path])
    let applyStart = Date(); let report = Importer.apply(plan, choice: ImportChoice(decisions: ticked), to: ws)
    print("import \(String(format: "%.1f", Date().timeIntervalSince(applyStart))) s: pictures \(report.pictures)/\(plan.pictureCount), rounds \(report.rounds)/\(plan.iterations.count), decisions \(report.decisions)/\(ticked.count), problems \(report.problems.count)")
    report.problems.prefix(10).forEach { print("  problem: \($0)") }
    let loadStart = Date(); let items = try ws.find(Query(includeArchived: true)); let lib = Library(items); _ = try ws.activity()
    print("open the board (items + activity) \(String(format: "%.2f", Date().timeIntervalSince(loadStart))) s")
    print("wall: \(lib.decided().count) decided (\(lib.count(.locked)) locked, \(lib.count(.chosen)) chosen), candidates \(lib.candidates().count), rounds \(lib.rounds().count)")
    print("topics: " + lib.topics().map { "\($0.name) \($0.decided)" }.joined(separator: ", "))
    for d in lib.decided() { print("  \(d.status!.rawValue) [\(d.topic ?? "-")] \(d["iteration"]?.stringValue ?? "") \(d.title.prefix(60)) — \(lib.pictures(of: d).count) pictures") }
    let again = Importer.apply(plan, choice: ImportChoice(decisions: ticked), to: ws)
    print("importing again adds: rounds \(again.rounds), decisions \(again.decisions), problems \(again.problems.count)")
    let checkStart = Date(); let problems = try ws.check()
    print("health check \(String(format: "%.1f", Date().timeIntervalSince(checkStart))) s: \(problems.count) problems"); problems.prefix(8).forEach { print("  \($0)") }
    exit(0)
}
if args.first == "check", args.count == 2 {      // reads an existing board and reports problems
    let problems = try Workspace.open(at: URL(fileURLWithPath: args[1])).check()
    print("health check: \(problems.count) problems"); problems.prefix(12).forEach { print("  \($0)") }
    exit(problems.isEmpty ? 0 : 1)
}
if args.first == "schema" {
    let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    print(String(decoding: try e.encode(Schema.jsonSchema()), as: UTF8.self)); exit(0)
}

// MARK: workers (each runs as its own process)

if args.first == "worker" {
    let ws = try Workspace.open(at: URL(fileURLWithPath: args[2]))
    let who = Actor.session("worker-\(getpid())")
    switch args[1] {
    case "add":
        for i in 0..<Int(args[3])! { try ws.addItem(.note, title: "note \(i)", by: who) }
    case "edit":
        var refused = 0
        for _ in 0..<Int(args[4])! {
            while true {
                let current = try ws.item(args[3])
                do { try ws.update(current.id, rev: current.rev, set: ["x-count": .int((current["x-count"]?.intValue ?? 0) + 1)], by: who); break }
                catch CoreError.stale { refused += 1 }
            }
        }
        print(refused)
    case "chaos":                       // writes until it is killed
        while true {
            do {
                try ws.addItem(.note, title: "chaos", fields: ["text": .string(String(repeating: "x", count: Int.random(in: 10...20_000)))], by: who)
                let current = try ws.item(args[3])
                try ws.update(current.id, rev: current.rev, set: ["text": .string(String(repeating: "y", count: Int.random(in: 10...20_000)))], by: who)
            } catch CoreError.stale {}
        }
    default: exit(2)
    }
    exit(0)
}

// MARK: tests

nonisolated(unsafe) var failures = 0
func result(_ name: String, _ ok: Bool, _ detail: String) {
    if !ok { failures += 1 }
    print("  \(ok ? "PASS" : "FAIL")  \(name.padding(toLength: 52, withPad: " ", startingAt: 0)) \(detail)")
}
func seconds(_ body: () throws -> Void) rethrows -> Double {
    let start = Date(); try body(); return Date().timeIntervalSince(start)
}

print("\n[1] 8 sessions adding 40 things each, all at once")
do {
    let ws = try tempBoard("add")
    let took = try seconds {
        let ps = try (0..<8).map { _ in try spawn(["worker", "add", ws.url.path, "40"]) }
        for (p, _) in ps { p.waitUntilExit(); if p.terminationStatus != 0 { failures += 1 } }
    }
    let kept = try ws.find().count, logged = try ws.activity().count, problems = try ws.check()
    result("things kept", kept == 320, "\(kept)/320")
    result("log lines readable", logged == 320, "\(logged)/320")
    result("health check", problems.isEmpty, "\(problems.count) problems, \(String(format: "%.1f", took)) s")
}

print("\n[2] 8 sessions editing the SAME thing 40 times each")
do {
    let ws = try tempBoard("edit")
    let item = try ws.addItem(.note, title: "shared", fields: ["x-count": 0], by: .owner)
    let ps = try (0..<8).map { _ in try spawn(["worker", "edit", ws.url.path, item.id, "40"]) }
    var refused = 0
    for (p, out) in ps {
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit(); refused += Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        if p.terminationStatus != 0 { failures += 1 }
    }
    let end = try ws.item(item.id), problems = try ws.check()
    result("edits kept", end["x-count"]?.intValue == 320 && end.rev == 321, "\(end["x-count"]?.intValue ?? 0)/320, rev \(end.rev)")
    result("stale saves refused and retried", refused > 0, "\(refused)")
    result("health check", problems.isEmpty, "\(problems.count) problems")
}

print("\n[3] 20 rounds: kill 6 writing sessions mid-write (force quit), then inspect")
do {
    let ws = try tempBoard("crash")
    let shared = try ws.addItem(.note, title: "shared", by: .owner)
    var errors: [Problem] = [], warnings = 0, killed = 0
    for _ in 0..<20 {
        let ps = try (0..<6).map { _ in try spawn(["worker", "chaos", ws.url.path, shared.id]) }
        Thread.sleep(forTimeInterval: Double.random(in: 0.15...0.7))
        for (p, _) in ps { kill(p.processIdentifier, SIGKILL); killed += 1 }   // only the processes started just above
        for (p, _) in ps { p.waitUntilExit() }
        let problems = try ws.check()
        errors += problems.filter { $0.severity == .error }
        warnings = problems.filter { $0.severity == .warning }.count
    }
    let total = try ws.find().count
    result("half-written or lost records", errors.isEmpty, "\(errors.count) errors after \(killed) force quits, \(total) things on the board")
    for e in errors.prefix(5) { print("        \(e)") }
    print("        interruptions left behind, all reported as warnings: \(warnings)")
    let current = try ws.item(shared.id)
    try ws.update(shared.id, rev: current.rev, set: ["title": "still writable"], by: .owner)
    result("board still writable (locks freed)", try ws.item(shared.id).title == "still writable", "yes")
}

print("\n[4] a board kept in git: two branches change it, then merge")
do {
    func git(_ dir: URL, _ a: [String]) throws -> Int32 {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        p.arguments = ["-C", dir.path, "-c", "user.email=stress@example.invalid", "-c", "user.name=stress", "-c", "commit.gpgsign=false"] + a
        p.standardOutput = Pipe(); p.standardError = Pipe(); try p.run(); p.waitUntilExit(); return p.terminationStatus
    }
    func commit(_ d: URL, _ message: String) throws { _ = try git(d, ["add", "-A"]); _ = try git(d, ["commit", "-qm", message]) }
    func merge(_ name: String, wantConflict: Bool, base: (Workspace) throws -> [String], ours: (Workspace, [String]) throws -> Void, theirs: (Workspace, [String]) throws -> Void) throws {
        let ws = try tempBoard("merge"); let d = ws.url
        _ = try git(d, ["init", "-q", "-b", "main"]); let ids = try base(ws); try commit(d, "base")
        _ = try git(d, ["checkout", "-qb", "slice"]); try theirs(ws, ids); try commit(d, "slice")
        _ = try git(d, ["checkout", "-q", "main"]); try ours(ws, ids); try commit(d, "main")
        let conflict = try git(d, ["merge", "-q", "--no-edit", "slice"]) != 0
        var detail = conflict ? "conflict" : "merged cleanly"
        var ok = conflict == wantConflict
        if !conflict { let errors = try ws.check().filter { $0.severity == .error }; ok = ok && errors.isEmpty; detail += ", health check: \(errors.count) errors" }
        result(name, ok, detail)
    }
    try merge("each branch adds something", wantConflict: false, base: { ws in [try ws.addItem(.note, title: "base", by: .owner).id] },
              ours: { ws, _ in try ws.addItem(.note, title: "main", by: .owner) }, theirs: { ws, _ in try ws.addItem(.note, title: "slice", by: .owner) })
    try merge("one moves a card, the other renames it", wantConflict: false, base: { ws in
        let id = try ws.addItem(.note, title: "card", by: .owner).id
        try ws.createBoard("look", title: "Look", by: .owner); try ws.place(id, on: "look", x: 0, y: 0, width: 200, by: .owner); return [id]
    }, ours: { ws, ids in try ws.move(ids[0], on: "look", rev: 1, x: 40, y: 8, by: .owner) },
       theirs: { ws, ids in try ws.update(ids[0], rev: 1, set: ["title": "renamed"], by: .owner) })
    try merge("both change the SAME thing (must stop for a human)", wantConflict: true, base: { ws in [try ws.addItem(.note, title: "x", by: .owner).id] },
              ours: { ws, ids in try ws.update(ids[0], rev: 1, set: ["title": "main"], by: .owner) },
              theirs: { ws, ids in try ws.update(ids[0], rev: 1, set: ["title": "slice"], by: .owner) })
}

print("\n[5] a large board")
do {
    let ws = try tempBoard("large"), n = 3000
    let adding = try seconds { for i in 0..<n { try ws.addItem(.decision, title: "decision \(i)", fields: ["topic": i % 2 == 0 ? "Tower" : "Tools"], by: .owner) } }
    var found = 0
    let finding = try seconds { found = try ws.find(Query(topic: "Tower")).count }
    var problems: [Problem] = []
    let checking = try seconds { problems = try ws.check() }
    result("\(n) things: search finds the right ones", found == n / 2, "\(found) in \(String(format: "%.2f", finding)) s")
    result("\(n) things: health check", problems.isEmpty, "\(String(format: "%.2f", checking)) s")
    print("        adding one thing took \(String(format: "%.1f", adding / Double(n) * 1000)) ms on average")
}

print(failures == 0 ? "\nALL PASSED" : "\n\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
