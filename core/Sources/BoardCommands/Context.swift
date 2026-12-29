import BoardCore
import CoreGraphics
import Foundation

struct Context {
    let environment: [String: String]
    let boardsFolder: URL

    mutating func dispatch(_ raw: [String]) throws -> CommandResult {
        var a = try Arguments(raw)
        let name = a.words.first ?? "help"
        if name == "help" || a.has("help") { return CommandResult(output: Help.text) }
        a = try Arguments(Self.dropFirstWord(raw))
        switch name {
        case "schema":
            try a.allow([], words: 0...0, "schema")
            return CommandResult(output: String(decoding: try JSONValue.encoder(pretty: true).encode(Schema.jsonSchema()), as: UTF8.self))
        case "find": return try find(a)
        case "get": return try get(a)
        case "boards": return try boards(a)
        case "graph": return try graph(a)
        case "purpose": return try purpose(a)
        case "activity": return try activity(a)
        case "check": return try check(a)
        case "add": return try add(a)
        case "sync": return try sync(a)
        case "status": return try status(a)
        case "export": return try export(a)
        case "update": return try update(a)
        case "decide": return try decide(a)
        case "archive": return try archive(a)
        case "need": return try need(a)
        case "link": return try link(a)
        case "unlink": return try unlink(a)
        case "board": return try newBoard(a)
        case "place": return try place(a)
        case "unplace": return try unplace(a)
        case "undo": return try undo(a)
        case "apply": return try apply(a)
        default: throw Failure.usage("there is no command \"\(name)\"")
        }
    }

    /// The arguments without the command's own name.
    static func dropFirstWord(_ raw: [String]) -> [String] {
        var i = 0
        while i < raw.count {
            if raw[i].hasPrefix("--") { i += Arguments.flagNames.contains(String(raw[i].dropFirst(2))) ? 1 : 2; continue }
            var rest = raw; rest.remove(at: i); return rest
        }
        return raw
    }

    // MARK: which board, and who

    func workspace(_ a: Arguments) throws -> Workspace {
        if let path = a["file"] ?? environment["CANVAS_FILE"] { return try Workspace.open(at: URL(fileURLWithPath: path)) }
        let found = ((try? FileManager.default.contentsOfDirectory(at: boardsFolder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == Product.packageExtension }.sorted { $0.path < $1.path }
        let names = found.map { $0.deletingPathExtension().lastPathComponent }
        if let game = a["game"] ?? environment["CANVAS_GAME"] {
            guard let i = names.firstIndex(where: { $0.caseInsensitiveCompare(game) == .orderedSame }) else {
                throw Failure.refused("no board for \"\(game)\" in \(boardsFolder.path). Boards: \(names.isEmpty ? "none" : names.joined(separator: ", "))")
            }
            return try Workspace.open(at: found[i])
        }
        if found.count == 1 { return try Workspace.open(at: found[0]) }
        if found.isEmpty { throw Failure.refused("no board yet. The owner creates one in the app; it appears in \(boardsFolder.path)") }
        throw Failure.usage("there are several boards; say which with --game: \(names.joined(separator: ", "))")
    }

    func session(_ a: Arguments) throws -> Actor {
        let name = (a["as"] ?? environment["CANVAS_SESSION"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw Failure.usage("say which session you are: --as <name> or CANVAS_SESSION") }
        guard !["owner", "you", "user"].contains(name.lowercased()), name.count <= 60 else {
            throw Failure.usage("\"\(name)\" isn't a session name. The command never acts as the owner.")
        }
        return .session(name)
    }
}
