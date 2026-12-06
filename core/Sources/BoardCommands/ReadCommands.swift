import BoardCore
import Foundation

extension Context {
    static func line(_ r: Record) -> String {
        let status = r.status.map { " [\($0.rawValue)]" } ?? ""
        let extra = [r.topic, r["iteration"]?.stringValue].compactMap { $0 }.joined(separator: ", ")
        return "\(r.id)  rev \(r.rev)  \(r.type?.rawValue ?? "?")\(status)  \(r.title.replacingOccurrences(of: "\n", with: " "))\(extra.isEmpty ? "" : "  (\(extra))")\(r.isArchived ? "  (put away)" : "")"
    }

    func find(_ a: Arguments) throws -> CommandResult {
        try a.allow(["type", "topic", "status", "text", "iter", "limit", "archived"], words: 0...0, "find [--type t] [--topic t] [--status s] [--text words] [--iter iter-NN] [--limit n]")
        var q = Query(topic: a["topic"], text: a["text"], includeArchived: a.has("archived"))
        if let t = a["type"] { guard let type = ItemType(rawValue: t) else { throw Failure.usage("--type is one of \(ItemType.allCases.map(\.rawValue).joined(separator: ", "))") }; q.type = type }
        if let s = a["status"] { guard let status = Status(rawValue: s) else { throw Failure.usage("--status is one of \(Status.allCases.map(\.rawValue).joined(separator: ", "))") }; q.status = status }
        let limit = Int(try a.number("limit") ?? 50)
        var found = try workspace(a).find(q)
        if let iteration = a["iter"] { found = found.filter { $0["iteration"]?.stringValue == iteration } }
        let shown = Array(found.prefix(max(limit, 0)))
        if a.has("json") { return CommandResult(output: Command.json(["total": .int(found.count), "items": .array(shown.map { .object($0.fields) })])) }
        var lines = shown.map(Self.line)
        if found.count > shown.count { lines.append("… \(found.count - shown.count) more (use --limit)") }
        return CommandResult(output: found.isEmpty ? "nothing matches" : lines.joined(separator: "\n"))
    }

    func get(_ a: Arguments) throws -> CommandResult {
        try a.allow([], words: 1...1, "get <id>")
        let ws = try workspace(a)
        let item = try ws.item(a.words[0])
        let on = ws.boards().filter { board in ws.cards(on: board.id).contains { $0.id == item.id } }.map(\.title)
        let connections = ws.links().compactMap { l -> Fields? in
            guard let s = LinkState(l), s.from == item.id || s.to == item.id else { return nil }
            return ["link": .string(l.id), "from": .string(s.from), "to": .string(s.to), "label": .string(s.label)]
        }
        if a.has("json") {
            return CommandResult(output: Command.json(["item": .object(item.fields), "onCanvases": .array(on.map { .string($0) }), "connections": .array(connections.map { .object($0) })]))
        }
        var lines = [Self.line(item)]
        for key in ["text", "quote", "page", "date", "decidedOn"] { if let v = item[key]?.stringValue { lines.append("  \(key): \(v)") } }
        if let art = item["art"]?.arrayValue?.compactMap(\.stringValue), !art.isEmpty { lines.append("  pictures: \(art.joined(separator: ", "))") }
        if let file = item["files"]?.arrayValue?.first?.objectValue {
            let where_ = switch ws.original(of: item) { case .original(let u): u.path; case .kept(let u): "\(u.path) (protected copy)"; case .missing: "original not found" }
            lines.append("  file: \(file["name"]?.stringValue ?? "") at \(where_)")
        }
        if !on.isEmpty { lines.append("  on canvases: \(on.joined(separator: ", "))") }
        for c in connections { lines.append("  \(c["link"]?.stringValue ?? ""): \(c["from"]?.stringValue ?? "") → \(c["to"]?.stringValue ?? "") \(c["label"]?.stringValue ?? "")") }
        return CommandResult(output: lines.joined(separator: "\n"))
    }

    func boards(_ a: Arguments) throws -> CommandResult {
        try a.allow([], words: 0...0, "boards")
        let ws = try workspace(a)
        let all = ws.boards().map { ($0, ws.cards(on: $0.id).count) }
        if a.has("json") {
            return CommandResult(output: Command.json(["canvases": .array(all.map { .object(["id": .string($0.0.id), "title": .string($0.0.title), "cards": .int($0.1)]) })]))
        }
        return CommandResult(output: all.isEmpty ? "no canvases yet" : all.map { "\($0.0.id)  \($0.0.title)  (\($0.1) cards)" }.joined(separator: "\n"))
    }

    func activity(_ a: Arguments) throws -> CommandResult {
        try a.allow(["limit"], words: 0...0, "activity [--limit n]")
        let entries = Array(try workspace(a).activity().suffix(max(Int(try a.number("limit") ?? 20), 0)).reversed())
        if a.has("json") {
            let list = try entries.map { try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode($0)) }
            return CommandResult(output: Command.json(["activity": .array(list)]))
        }
        return CommandResult(output: entries.map { "\($0.entry)  \($0.at)  \($0.actor)  \($0.action)  \($0.path)\($0.ownerSaid.map { "  “\($0)”" } ?? "")" }.joined(separator: "\n"))
    }

    func check(_ a: Arguments) throws -> CommandResult {
        try a.allow([], words: 0...0, "check")
        let problems = try workspace(a).check()
        let failed = problems.contains { $0.severity == .error }
        if a.has("json") { return CommandResult(output: Command.json(["problems": .array(problems.map { .string($0.description) })]), code: failed ? 1 : 0) }
        return CommandResult(output: problems.isEmpty ? "the board is healthy" : problems.map(\.description).joined(separator: "\n"), code: failed ? 1 : 0)
    }

    func graph(_ a: Arguments) throws -> CommandResult {
        try a.allow(["around"], words: 0...0, "graph [--around id]")
        let g = try workspace(a).graph()
        if let id = a["around"] {
            guard let node = g.node(id) else { throw CoreError.notFound(id) }
            let near = g.neighbours(of: id)
            if a.has("json") {
                return CommandResult(output: Command.json(["node": .string(node.id), "neighbours": .array(near.map { n in
                    .object(["id": .string(n.node.id), "kind": .string(n.node.kind.rawValue), "title": .string(n.node.title), "line": .string(n.edge.kind.rawValue), "label": .string(n.edge.label)])
                })]))
            }
            var lines = ["\(node.kind.rawValue)  \(node.id)  \(node.title.replacingOccurrences(of: "\n", with: " "))"]
            for n in near.sorted(by: { ($0.edge.kind.rawValue, $0.node.id) < ($1.edge.kind.rawValue, $1.node.id) }) {
                lines.append("  \(n.edge.kind.rawValue)\(n.edge.label.isEmpty ? "" : " “\(n.edge.label)”")  \(n.node.kind.rawValue)  \(n.node.id)  \(n.node.title.replacingOccurrences(of: "\n", with: " "))")
            }
            return CommandResult(output: lines.joined(separator: "\n"))
        }
        if a.has("json") {
            return CommandResult(output: Command.json([
                "nodes": .array(g.nodes.map { n in .object(["id": .string(n.id), "kind": .string(n.kind.rawValue), "title": .string(n.title)]) }),
                "edges": .array(g.edges.map { e in .object(["from": .string(e.from), "to": .string(e.to), "kind": .string(e.kind.rawValue), "label": .string(e.label)]) })]))
        }
        let s = g.summary
        let line = { (k: BoardGraph.EdgeKind) in s.edges[k] ?? 0 }
        return CommandResult(output: """
            dots:   \(s.pictures) pictures, \(s.rounds) rounds, \(s.decisions) decisions, \(s.topics) topics, \(s.notes) notes (only those on a line)
            lines:  \(line(.madeIn)) made in a round, \(line(.nextRound)) next round, \(line(.topic)) under a topic (all worked out)
                    \(line(.decided)) decision to picture, \(line(.replaces)) replaced by, \(line(.drawn)) drawn with words (all recorded)
            decisions with pictures: \(s.decisionsWithPictures) of \(s.decisions); \(s.picturesInDecisions) pictures belong to a decision
            """)
    }
}
