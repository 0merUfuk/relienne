import BoardCore
import CoreGraphics
import Foundation

extension Context {
    func done(_ a: Arguments, _ item: Record, _ verb: String) -> CommandResult {
        if a.has("json") { return CommandResult(output: Command.json(["item": .object(item.fields)])) }
        return CommandResult(output: "\(verb): \(Self.line(item))")
    }
    func said(_ a: Arguments, _ message: String, _ fields: Fields) -> CommandResult {
        CommandResult(output: a.has("json") ? Command.json(fields) : message)
    }

    func add(_ a: Arguments) throws -> CommandResult {
        let shape = "add art <file> | add note <text> | add decision <title>  [--title t] [--topic t] [--iter iter-NN] [--art id,id] [--quote words] [--page url] [--id id]"
        try a.allow(["title", "topic", "iter", "art", "quote", "page", "id"], words: 2...2, shape)
        let kind = a.words[0], what = a.words[1]
        let who = try session(a), page = try a.page()
        let ws = try workspace(a)
        var fields: Fields = [:]
        if let topic = a["topic"] { fields["topic"] = .string(topic) }
        if let iteration = a["iter"] { fields["iteration"] = .string(iteration) }
        switch kind {
        case "art":
            guard a["art"] == nil, a["quote"] == nil, page == nil, a["id"] == nil else { throw Failure.usage(shape) }
            let item = try ws.addArt(URL(fileURLWithPath: what), title: a["title"], topic: a["topic"], iteration: a["iter"], by: who)
            return done(a, item, "picture")
        case "note":
            guard a["art"] == nil, a["quote"] == nil, page == nil, a["title"] == nil else { throw Failure.usage(shape) }
            let text = what.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw Failure.usage("a note needs some words") }
            fields["text"] = .string(text)
            return done(a, try ws.addItem(.note, title: CanvasEdit.noteTitle(text), id: a["id"], fields: fields, by: who), "added")
        case "decision":
            guard a["title"] == nil else { throw Failure.usage(shape) }
            if let list = a["art"] {
                let ids = list.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                for id in ids where try ws.item(id).type != .art { throw Failure.refused("\(id) isn't a picture") }
                fields["art"] = .array(ids.map { .string($0) })
            }
            if let quote = a["quote"] { fields["quote"] = .string(quote) }
            if let page { fields["page"] = .string(page) }
            fields["status"] = "candidate"
            return done(a, try ws.addItem(.decision, title: what, id: a["id"], fields: fields, by: who), "added")
        default: throw Failure.usage(shape)
        }
    }

    func update(_ a: Arguments) throws -> CommandResult {
        let shape = "update <id> --if-rev n [--title t] [--topic t] [--text t] [--quote words] [--page url] [--owner-said words]"
        try a.allow(["if-rev", "title", "topic", "text", "quote", "page", "owner-said"], words: 1...1, shape)
        var set: Fields = [:]
        for key in ["title", "topic", "text", "quote"] { if let v = a[key] { set[key] = .string(v) } }
        if let page = try a.page() { set["page"] = .string(page) }
        guard !set.isEmpty else { throw Failure.usage("nothing to change. Usage: canvas \(shape)") }
        let rev = try a.revision(), who = try session(a)
        return done(a, try workspace(a).update(a.words[0], rev: rev, set: set, by: who, ownerSaid: a["owner-said"]), "changed")
    }

    func decide(_ a: Arguments) throws -> CommandResult {
        let shape = "decide <id> --if-rev n (--lock | --choose | --candidate | --supersede) [--owner-said words] [--page url]"
        try a.allow(["if-rev", "lock", "choose", "candidate", "supersede", "owner-said", "page"], words: 1...1, shape)
        let picked = [("lock", Status.locked), ("choose", .chosen), ("candidate", .candidate), ("supersede", .superseded)].filter { a.has($0.0) }
        guard picked.count == 1 else { throw Failure.usage("pick exactly one. Usage: canvas \(shape)") }
        let status = picked[0].1
        let words = a["owner-said"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        // Choosing and locking are the owner's decisions. A session may only record them, in the owner's words.
        if (status == .locked || status == .chosen) && (words ?? "").isEmpty {
            throw Failure.refused("to mark something \(status.rawValue), quote the owner's own words with --owner-said. Never invent them.")
        }
        let rev = try a.revision(), who = try session(a), page = try a.page()
        var set: Fields = ["status": .string(status.rawValue)]
        if let page { set["page"] = .string(page) }
        if let words, !words.isEmpty, status == .locked || status == .chosen {
            set["quote"] = .string(words)
            set["decidedOn"] = .string(String(Date().ISO8601Format(.iso8601(timeZone: .current)).prefix(10)))
        }
        let item = try workspace(a).update(a.words[0], rev: rev, set: set, by: who, ownerSaid: words, action: "mark \(status.rawValue)")
        return done(a, item, status.rawValue)
    }

    func archive(_ a: Arguments) throws -> CommandResult {
        try a.allow(["if-rev", "owner-said"], words: 1...1, "archive <id> --if-rev n [--owner-said words]")
        let rev = try a.revision(), who = try session(a)
        return done(a, try workspace(a).archive(a.words[0], rev: rev, by: who, ownerSaid: a["owner-said"]), "put away (nothing is deleted)")
    }

    func need(_ a: Arguments) throws -> CommandResult {
        let shape = "need <title> [--text t] [--page url] [--topic t]  |  need --done <id> --if-rev n (--answer words | --not-needed reason) [--decision title [--lock | --choose | --candidate] [--owner-said words] [--topic t] [--art id,id] [--page url]]"
        try a.allow(["text", "page", "topic", "done", "if-rev", "answer", "not-needed", "decision", "lock", "choose", "candidate", "owner-said", "art"], words: 1...1, shape)
        let who = try session(a)
        if a.has("done") {
            let rev = try a.revision(), ws = try workspace(a), page = try a.page()
            let answer = a["answer"]?.trimmingCharacters(in: .whitespacesAndNewlines)
            let notNeeded = a["not-needed"]?.trimmingCharacters(in: .whitespacesAndNewlines)
            let hasAnswer = !(answer ?? "").isEmpty
            let hasNotNeeded = !(notNeeded ?? "").isEmpty
            guard hasAnswer != hasNotNeeded else {
                if hasAnswer && hasNotNeeded { throw Failure.usage("pick either --answer or --not-needed, not both. Usage: canvas \(shape)") }
                throw Failure.usage("closing a question needs --answer <words> or --not-needed <reason>. Usage: canvas \(shape)")
            }
            let statusFlags = [("lock", Status.locked), ("choose", .chosen), ("candidate", .candidate)].filter { a.has($0.0) }
            if a["decision"] == nil && (!statusFlags.isEmpty || a["owner-said"] != nil || a["art"] != nil) {
                throw Failure.usage("--lock, --choose, --candidate, --owner-said and --art need --decision <title>. Usage: canvas \(shape)")
            }
            guard statusFlags.count <= 1 else { throw Failure.usage("pick at most one of --lock, --choose, --candidate. Usage: canvas \(shape)") }
            let resolution: NeedResolution = hasAnswer ? .answered(answer!) : .notNeeded(notNeeded!)
            var spec: NeedDecisionSpec?
            if let decisionTitle = a["decision"] {
                let status = statusFlags.first?.1 ?? .candidate
                let artIDs = a["art"]?.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } ?? []
                spec = NeedDecisionSpec(title: decisionTitle, status: status, topic: a["topic"], art: artIDs, page: page, ownerSaid: a["owner-said"])
            }
            let result = try ws.resolveNeed(a.words[0], rev: rev, resolution: resolution, decision: spec, by: who)
            if a.has("json") {
                var out: Fields = ["item": .object(result.need.fields)]
                if let d = result.decision { out["decision"] = .object(d.fields) }
                return CommandResult(output: Command.json(out))
            }
            var message = "resolved: \(Self.line(result.need))"
            if let d = result.decision {
                message += "\ndecision: \(Self.line(d))"
            } else if hasAnswer {
                message += "\ntip: if this settles a look or rule, record it with `canvas add decision \"<title>\" --quote \"<owner words>\"` (or pass --decision next time)"
            }
            return CommandResult(output: message)
        }
        guard a["if-rev"] == nil, a["answer"] == nil, a["not-needed"] == nil, a["decision"] == nil,
              !a.has("lock"), !a.has("choose"), !a.has("candidate"), a["owner-said"] == nil, a["art"] == nil else {
            throw Failure.usage(shape)
        }
        var fields: Fields = ["askedBy": .string(who.name)]
        if let text = a["text"] { fields["text"] = .string(text) }
        if let topic = a["topic"] { fields["topic"] = .string(topic) }
        if let page = try a.page() { fields["page"] = .string(page) }
        return done(a, try workspace(a).addItem(.need, title: a.words[0], fields: fields, by: who), "asked the owner")
    }

    func link(_ a: Arguments) throws -> CommandResult {
        try a.allow(["label"], words: 2...2, "link <from-id> <to-id> [--label words]")
        let who = try session(a)
        let record = try workspace(a).link(a.words[0], a.words[1], label: a["label"] ?? "", by: who)
        return said(a, "connected: \(record.id)", ["link": .object(record.fields)])
    }

    func unlink(_ a: Arguments) throws -> CommandResult {
        try a.allow([], words: 1...1, "unlink <link-id>")
        let who = try session(a), ws = try workspace(a)
        guard let record = ws.links().first(where: { $0.id == a.words[0] }), let state = LinkState(record) else { throw CoreError.notFound("connection \(a.words[0])") }
        try ws.perform(.link(record.id, from: state, to: nil), on: "", by: who)
        return said(a, "removed the connection", ["removed": .string(record.id)])
    }

    func newBoard(_ a: Arguments) throws -> CommandResult {
        try a.allow(["id"], words: 2...2, "board new <name>")
        guard a.words[0] == "new" else { throw Failure.usage("usage: canvas board new <name>") }
        let title = a.words[1].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw Failure.usage("a canvas needs a name") }
        let who = try session(a), ws = try workspace(a)
        guard !ws.boards().contains(where: { $0.title.caseInsensitiveCompare(title) == .orderedSame }) else { throw Failure.refused("there is already a canvas called \(title)") }
        let record = try ws.createBoard(a["id"] ?? "canvas-" + UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "").prefix(12), title: title, by: who)
        return said(a, "new canvas: \(record.id)  \(record.title)", ["canvas": .object(record.fields)])
    }

    private func canvas(_ a: Arguments, in ws: Workspace) throws -> Record {
        guard let name = a["board"] else { throw Failure.usage("say which canvas with --board <name>") }
        let all = ws.boards()
        if let exact = all.first(where: { $0.id == name }) { return exact }
        let named = all.filter { $0.title.caseInsensitiveCompare(name) == .orderedSame }
        if named.count == 1 { return named[0] }
        throw Failure.refused(named.isEmpty ? "no canvas \"\(name)\". Canvases: \(all.map(\.title).joined(separator: ", "))" : "several canvases are called \"\(name)\"; use the id from `canvas boards`")
    }

    func place(_ a: Arguments) throws -> CommandResult {
        try a.allow(["board", "x", "y"], words: 1...1, "place <id> --board <canvas> [--x n --y n]")
        let x = try a.number("x"), y = try a.number("y")
        guard (x == nil) == (y == nil) else { throw Failure.usage("give both --x and --y, or neither") }
        let who = try session(a), ws = try workspace(a)
        let board = try canvas(a, in: ws), item = try ws.item(a.words[0])
        guard !item.isArchived, item.type != .iteration, item.type != .need else { throw Failure.refused("\(item.id) can't be put on a canvas") }
        let cards = ws.cards(on: board.id)
        let current = cards.first { $0.id == item.id }.flatMap(CardState.init)
        let width = current?.width ?? CardState.defaultWidth
        let target: CardState
        if let x, let y { target = CardState(x: x, y: y, width: width) }
        else if let current { return said(a, "already on \(board.title) at \(Int(current.x)), \(Int(current.y)). Give --x and --y to move it.", ["x": .double(current.x), "y": .double(current.y)]) }
        else {
            // A free place near what's already there, so nothing the owner arranged is covered.
            let taken = cards.compactMap(CardState.init)
            let start = CGPoint(x: taken.map(\.x).min() ?? 0, y: taken.map(\.y).min() ?? 0)
            let spot = CardState.freeSpot(near: start, width: width, avoiding: taken.map(\.frame))
            target = CardState(x: spot.x.rounded(), y: spot.y.rounded(), width: width)
        }
        try ws.setCard(item.id, on: board.id, from: current, to: target, by: who)
        return said(a, "on \(board.title) at \(Int(target.x)), \(Int(target.y))", ["canvas": .string(board.id), "x": .double(target.x), "y": .double(target.y)])
    }

    func unplace(_ a: Arguments) throws -> CommandResult {
        try a.allow(["board"], words: 1...1, "unplace <id> --board <canvas>")
        let who = try session(a), ws = try workspace(a)
        let board = try canvas(a, in: ws)
        guard let current = ws.cards(on: board.id).first(where: { $0.id == a.words[0] }).flatMap(CardState.init) else { throw Failure.refused("\(a.words[0]) isn't on \(board.title)") }
        try ws.setCard(a.words[0], on: board.id, from: current, to: nil, by: who)
        return said(a, "taken off \(board.title) (it stays on the board)", ["canvas": .string(board.id)])
    }

    func undo(_ a: Arguments) throws -> CommandResult {
        try a.allow(["owner-said"], words: 1...1, "undo <entry-id> [--owner-said words]")
        let who = try session(a)
        let record = try workspace(a).undo(a.words[0], by: who, ownerSaid: a["owner-said"])
        return said(a, "undone: \(record.id) is now at rev \(record.rev)", ["record": .object(record.fields)])
    }

    /// Several commands from a file. `--dry-run` runs them on a throwaway copy of the board first.
    /// It is not all-or-nothing: it stops at the first problem and says how far it got.
    func apply(_ a: Arguments) throws -> CommandResult {
        try a.allow(["dry-run"], words: 1...1, "apply <changes.json> [--dry-run]")
        let who = try session(a), ws = try workspace(a)
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: a.words[0])),
              let steps = try? JSONDecoder().decode([[String]].self, from: data), !steps.isEmpty
        else { throw Failure.usage("the file must be a JSON list of commands, like [[\"add\",\"note\",\"hello\"]]") }
        for step in steps where step.first == "apply" || step.contains(where: { ["--as", "--file", "--game"].contains($0) }) {
            throw Failure.usage("a batch can't run another batch, or change the board or the session")
        }
        var target = ws.url
        var copy: URL?
        if a.has("dry-run") {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("canvas-dry-run-" + UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            target = folder.appendingPathComponent(ws.url.lastPathComponent)
            try FileManager.default.copyItem(at: ws.url, to: target)
            copy = folder
        }
        defer { if let copy { try? FileManager.default.removeItem(at: copy) } }
        var lines: [String] = []
        var finished = 0
        var code: Int32 = 0
        for (n, step) in steps.enumerated() {
            let r = Command.run(step + ["--file", target.path, "--as", who.name], environment: [:], boardsFolder: boardsFolder)
            lines.append("\(n + 1). \(r.code == 0 ? r.output : r.error)")
            if r.code != 0 { code = r.code; break }
            finished += 1
        }
        let summary = "\(a.has("dry-run") ? "dry run (nothing was changed): " : "")\(finished) of \(steps.count) done"
        if a.has("json") { return CommandResult(output: Command.json(["done": .int(finished), "of": .int(steps.count), "dryRun": .bool(a.has("dry-run")), "steps": .array(lines.map { .string($0) })]), code: code) }
        return CommandResult(output: (lines + [summary]).joined(separator: "\n"), code: code)
    }
}
