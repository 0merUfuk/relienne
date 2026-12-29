import BoardCore
import BoardImport
import Foundation

extension Context {
    static func line(_ r: Record) -> String {
        let status = r.status.map { " [\($0.rawValue)]" } ?? ""
        var needTag = ""
        if r.type == .need {
            if r.isArchived {
                if r["answer"]?.stringValue != nil { needTag = " [answered]" }
                else if r["notNeeded"]?.stringValue != nil { needTag = " [not needed]" }
            } else if let days = Library.ageDays(of: r) {
                needTag = days >= Library.staleNeedDays ? " [open \(days)d — stale]" : (days > 0 ? " [open \(days)d]" : "")
            }
        }
        let extra = [r.topic, r["iteration"]?.stringValue].compactMap { $0 }.joined(separator: ", ")
        return "\(r.id)  rev \(r.rev)  \(r.type?.rawValue ?? "?")\(status)\(needTag)  \(r.title.replacingOccurrences(of: "\n", with: " "))\(extra.isEmpty ? "" : "  (\(extra))")\(r.isArchived ? "  (put away)" : "")"
    }

    func find(_ a: Arguments) throws -> CommandResult {
        try a.allow(["type", "topic", "status", "text", "iter", "limit", "archived"], words: 0...0, "find [--type t] [--topic t] [--status s] [--text words] [--iter iter-NN] [--limit n]")
        var q = Query(topic: a["topic"], text: a["text"], includeArchived: a.has("archived"))
        if let t = a["type"] { guard let type = ItemType(rawValue: t) else { throw Failure.usage("--type is one of \(ItemType.allCases.map(\.rawValue).joined(separator: ", "))") }; q.type = type }
        if let s = a["status"] { guard let status = Status(rawValue: s) else { throw Failure.usage("--status is one of \(Status.allCases.map(\.rawValue).joined(separator: ", "))") }; q.status = status }
        let limit = Int(try a.number("limit") ?? 50)
        let ws = try workspace(a)
        let allItems = try ws.find(Query(includeArchived: true))
        let searchWords = q.text.map(Search.words) ?? []
        var found = allItems.filter { r in
            if !q.includeArchived && r.isArchived { return false }
            if let t = q.type, r.type != t { return false }
            if let t = q.topic, r.topic?.caseInsensitiveCompare(t) != .orderedSame { return false }
            if let s = q.status, r.status != s { return false }
            if !searchWords.isEmpty && !Search.matches(r, searchWords) { return false }
            return true
        }
        if let iteration = a["iter"] { found = found.filter { $0["iteration"]?.stringValue == iteration } }
        let shown = Array(found.prefix(max(limit, 0)))

        let openNeeds = allItems.filter { !$0.isArchived && $0.type == .need }
        let staleNeeds = openNeeds.filter { Library.isStaleNeed($0) }
        let syncInfo = Sync.status(ws)
        let pendingMatches = Self.matchingPendingDecisions(syncInfo.pending, words: searchWords, topic: q.topic)

        if a.has("json") {
            var out: Fields = [
                "total": .int(found.count),
                "items": .array(shown.map { .object($0.fields) }),
                "sync": .object(Self.syncJSON(syncInfo)),
                "openNeeds": .int(openNeeds.count),
                "staleNeeds": .int(staleNeeds.count),
            ]
            if !pendingMatches.isEmpty {
                out["pendingMatches"] = .array(pendingMatches.map { d in
                    var o: Fields = ["id": .string(d.id), "title": .string(d.title), "status": .string(d.status), "topic": .string(d.topic), "sourceFile": .string(d.sourceFile)]
                    if let date = d.date { o["date"] = .string(date) }
                    if let doubt = d.doubt { o["doubt"] = .string(doubt) }
                    return .object(o)
                })
            }
            return CommandResult(output: Command.json(out))
        }

        var lines = shown.map(Self.line)
        if found.isEmpty { lines.append("nothing matches") }
        else if found.count > shown.count { lines.append("… \(found.count - shown.count) more (use --limit)") }
        if !pendingMatches.isEmpty {
            lines.append("not on board yet (waiting for owner review):")
            for d in pendingMatches {
                let meta = [d.date, d.sourceFile].compactMap { $0 }.joined(separator: ", ")
                lines.append("  [waiting] \(d.title) (\(meta))")
            }
        }
        lines.append(Self.syncLine(syncInfo, openNeeds: openNeeds.count, staleNeeds: staleNeeds.count))
        return CommandResult(output: lines.joined(separator: "\n"))
    }

    static func matchingPendingDecisions(_ pending: PendingSummary?, words: [String], topic: String?) -> [PendingDecision] {
        guard !words.isEmpty, let items = pending?.decisionItems, !items.isEmpty else { return [] }
        return Array(items.filter { d in
            if let topic, d.topic.caseInsensitiveCompare(topic) != .orderedSame { return false }
            let hay = [d.title, d.topic, d.sourceFile, d.date ?? ""].joined(separator: " ")
            return words.allSatisfy { hay.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }.prefix(5))
    }

    static func syncJSON(_ info: SyncStatus) -> Fields {
        var o: Fields = ["stale": .bool(info.isStale())]
        if let iso = info.lastSyncedISO { o["lastSyncedAt"] = .string(iso) }
        if let days = info.ageDays() { o["ageDays"] = .int(days) }
        if let p = info.pending {
            o["waiting"] = .object([
                "pictures": .int(p.pictures),
                "videos": .int(p.videos),
                "models": .int(p.models),
                "rounds": .int(p.rounds),
                "decisions": .int(p.decisions),
                "waitingFiles": .int(p.waitingFiles),
            ])
        } else {
            o["waiting"] = .null
        }
        return o
    }

    static func syncLine(_ info: SyncStatus, openNeeds: Int, staleNeeds: Int) -> String {
        var parts: [String] = []
        if let p = info.pending {
            var waiting: [String] = []
            if p.pictures > 0 { waiting.append("\(p.pictures) picture\(p.pictures == 1 ? "" : "s")") }
            if p.videos > 0 { waiting.append("\(p.videos) video\(p.videos == 1 ? "" : "s")") }
            if p.models > 0 { waiting.append("\(p.models) 3D model\(p.models == 1 ? "" : "s")") }
            if p.rounds > 0 { waiting.append("\(p.rounds) round\(p.rounds == 1 ? "" : "s")") }
            if p.waitingFiles > 0 { waiting.append("\(p.waitingFiles) file\(p.waitingFiles == 1 ? "" : "s") still writing") }
            if !waiting.isEmpty { parts.append(waiting.joined(separator: ", ") + " waiting") }
            if p.decisions > 0 { parts.append("\(p.decisions) decision\(p.decisions == 1 ? "" : "s") waiting for the owner") }
        } else {
            parts.append("run `canvas sync` to check for new files and waiting decisions")
        }
        if staleNeeds > 0 {
            parts.append("\(staleNeeds) of \(openNeeds) open question\(openNeeds == 1 ? "" : "s") waiting >\(Library.staleNeedDays)d")
        }
        let head = "sync: last synced \(info.ageLabel())"
        return parts.isEmpty ? head : "\(head) — \(parts.joined(separator: "; "))"
    }

    func status(_ a: Arguments) throws -> CommandResult {
        try a.allow(["short"], words: 0...0, "status [--short]")
        let ws = try workspace(a)
        let info = Sync.status(ws)
        let openNeeds = try ws.find(Query(type: .need))
        let staleNeeds = openNeeds.filter { Library.isStaleNeed($0) }
        if a.has("json") {
            return CommandResult(output: Command.json([
                "sync": .object(Self.syncJSON(info)),
                "openNeeds": .int(openNeeds.count),
                "staleNeeds": .int(staleNeeds.count),
                "staleNeedIds": .array(staleNeeds.map { .string($0.id) }),
            ]))
        }
        if a.has("short") {
            var bits: [String] = ["synced \(info.ageLabel())"]
            if let p = info.pending {
                let items = p.pictures + p.videos + p.models + p.rounds
                if items > 0 { bits.append("\(items) item\(items == 1 ? "" : "s") waiting") }
                if p.decisions > 0 { bits.append("\(p.decisions) decision\(p.decisions == 1 ? "" : "s") waiting") }
            } else {
                bits.append("run canvas sync")
            }
            if staleNeeds.count > 0 { bits.append("\(staleNeeds.count) stale question\(staleNeeds.count == 1 ? "" : "s")") }
            return CommandResult(output: "\(Product.name): " + bits.joined(separator: ", "))
        }
        var lines = [Self.syncLine(info, openNeeds: openNeeds.count, staleNeeds: staleNeeds.count)]
        if !staleNeeds.isEmpty {
            lines.append("stale open questions:")
            for n in staleNeeds { lines.append("  \(Self.line(n))") }
        }
        return CommandResult(output: lines.joined(separator: "\n"))
    }

    func export(_ a: Arguments) throws -> CommandResult {
        let shape = "export decisions [--format markdown|json] [--since YYYY-MM-DD] [--status locked|chosen|candidate|superseded]"
        try a.allow(["format", "since", "status"], words: 1...1, shape)
        guard a.words[0] == "decisions" else { throw Failure.usage("usage: canvas \(shape)") }
        let format = a.has("json") ? "json" : (a["format"] ?? "markdown").lowercased()
        guard format == "markdown" || format == "json" else { throw Failure.usage("--format is markdown or json. Usage: canvas \(shape)") }
        let since = a["since"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let since, !since.isEmpty, since.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) == nil {
            throw Failure.usage("--since needs YYYY-MM-DD, not \"\(since)\"")
        }
        var statusFilter: Status?
        if let s = a["status"] {
            guard let parsed = Status(rawValue: s) else { throw Failure.usage("--status is one of \(Status.allCases.map(\.rawValue).joined(separator: ", "))") }
            statusFilter = parsed
        }
        let ws = try workspace(a)
        let game = try ws.settings().game
        let info = Sync.status(ws)
        let allItems = try ws.find(Query(includeArchived: true))
        let lib = Library(allItems)
        let decisions = allItems.filter { r in
            guard !r.isArchived, r.type == .decision else { return false }
            if let statusFilter, r.status != statusFilter { return false }
            if let since, !since.isEmpty, lib.day(r) < since { return false }
            return true
        }.sorted { a, b in
            let (da, db) = (lib.day(a), lib.day(b))
            if da != db { return da > db }
            return a.title.localizedStandardCompare(b.title) == .orderedAscending
        }
        if format == "json" {
            return CommandResult(output: Command.json([
                "game": .string(game),
                "total": .int(decisions.count),
                "sync": .object(Self.syncJSON(info)),
                "decisions": .array(decisions.map { .object($0.fields) }),
            ]))
        }
        var lines: [String] = [
            "# Decisions — \(game)",
            "",
            "Generated from \(Product.name) (`canvas export decisions`). Edit on the board, not here.",
            "Last synced: \(info.ageLabel()) · \(decisions.count) decision\(decisions.count == 1 ? "" : "s")",
            "",
        ]
        if decisions.isEmpty {
            lines.append("No matching decisions.")
        } else {
            for d in decisions {
                let status = d.status?.rawValue ?? "candidate"
                let day = lib.day(d)
                var meta: [String] = [status]
                if !day.isEmpty { meta.append(day) }
                if let topic = d.topic { meta.append(topic) }
                if let iter = d["iteration"]?.stringValue { meta.append(iter) }
                meta.append(d.id)
                var bullet = "- **\(d.title)** (\(meta.joined(separator: ", ")))"
                if let quote = d["quote"]?.stringValue, !quote.isEmpty { bullet += " — \"\(quote)\"" }
                if let page = d["page"]?.stringValue, !page.isEmpty { bullet += " · \(page)" }
                if let fromNeed = d["fromNeed"]?.stringValue, !fromNeed.isEmpty { bullet += " · from `\(fromNeed)`" }
                lines.append(bullet)
            }
        }
        return CommandResult(output: lines.joined(separator: "\n"))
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
        for key in ["text", "quote", "page", "date", "decidedOn", "answer", "notNeeded", "decisionId", "fromNeed"] { if let v = item[key]?.stringValue { lines.append("  \(key): \(v)") } }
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
