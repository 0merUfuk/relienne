import Foundation

/// What a round's own files say about it. Nothing is guessed: a line that isn't written stays empty.
public struct RoundDetails: Sendable, Equatable {
    public var folder: URL
    public var date: String?
    public var madeBy: String?
    /// The generator ids written down, such as `bytedance/seedream/v5.5/edit`.
    public var model: String?
    /// How it was made, in the round's words, when no generator id is written.
    public var method: String?
    public var cost: String?
    /// The comparison page. Only secure web links.
    public var page: URL?
    public var notes: String?
    public var prompt: String?

    /// The folder of a round, found next to the files of its pictures. The copy with the newest notes wins.
    public static func folder(of round: String, near files: [String]) -> URL? {
        let fm = FileManager.default
        var seen = Set<String>()
        let found = files.compactMap { path -> (Date, URL)? in
            let folder = URL(fileURLWithPath: path).deletingLastPathComponent()
            guard folder.lastPathComponent == round, seen.insert(folder.path).inserted, fm.fileExists(atPath: folder.path) else { return nil }
            let written = ["_notes.md", "_prompt.md"].compactMap {
                try? folder.appendingPathComponent($0).resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            }.max()
            return (written ?? .distantPast, folder)
        }
        return found.max { $0.0 < $1.0 }?.1
    }

    public static func read(folder: URL) -> RoundDetails {
        func text(_ name: String) -> String? {
            guard let s = try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8) else { return nil }
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        let notes = text("_notes.md") ?? text("README.md"), prompt = text("_prompt.md")
        var d = parse(notes: notes, prompt: prompt)
        d.folder = folder
        return d
    }

    static func parse(notes: String?, prompt: String?) -> RoundDetails {
        var d = RoundDetails(folder: URL(fileURLWithPath: "/"))
        let noteLines = notes?.components(separatedBy: "\n") ?? [], promptLines = prompt?.components(separatedBy: "\n") ?? []
        let lines = noteLines + promptLines
        func values(_ key: String, in lines: [String]) -> [String] {
            // "**Date:** 2026-12-01. **Session:** batch A2." holds two; "- Endpoint: x" has no bold.
            let pattern = #"(?:\*\*"# + key + #":\*\*|\*\*"# + key + #"\*\*:|^\s*(?:[-*]\s+)?"# + key + #":)\s*((?:(?!\*\*).)+)"#
            return lines.compactMap { Text.first(pattern, $0)?[1] }.map(clean).filter { !$0.isEmpty }
        }
        let day = #"20\d\d-\d\d-\d\d"#
        d.date = values("Date", in: lines).lazy.compactMap { Text.first(day, $0)?[0] }.first
            ?? [noteLines.first, promptLines.first].compactMap { $0 }.lazy.compactMap { Text.first(day, $0)?[0] }.first
        d.madeBy = values("Session", in: lines).first ?? values("Made by", in: lines).first
        var models: [String] = []
        for value in values("Model", in: promptLines + noteLines) + values("Endpoint", in: promptLines + noteLines) {
            for found in Text.matches(#"\b[a-z0-9][a-z0-9._-]*(?:/[a-z0-9][a-z0-9._-]*)+"#, value).compactMap({ $0[0] }) {
                let id = found.trimmingCharacters(in: CharacterSet(charactersIn: "."))
                // "_inputs/front.png" is a file, not a generator.
                if Text.has(#"\.(png|jpe?g|webp|glb|fbx|blend|mp4|json|md|py)$"#, id) || id.hasPrefix("_") || models.contains(id) { continue }
                models.append(id)
            }
        }
        d.model = models.isEmpty ? nil : models.joined(separator: ", ")
        let methods = values("Method", in: lines)
        if d.model == nil { d.method = methods.first.map { shortened(sentence($0), to: 90) } }
        d.cost = values("Cost", in: lines).first
            ?? (methods + values("Contents", in: lines)).lazy.compactMap { Text.first(#"about \$\d+(?:\.\d+)?"#, $0)?[0] }.first
        d.page = (notes.flatMap(Text.page) ?? prompt.flatMap(Text.page)).flatMap { URL(string: $0) }.flatMap { $0.scheme == "https" && $0.host != nil ? $0 : nil }
        d.notes = notes.map(readable)
        d.prompt = prompt.map(readable)
        return d
    }

    private static func clean(_ s: String) -> String {
        var s = s.replacingOccurrences(of: "`", with: "").trimmingCharacters(in: .whitespaces)
        while s.hasSuffix(".") || s.hasSuffix(";") { s.removeLast() }
        return s
    }
    private static func sentence(_ s: String) -> String {
        s.range(of: #"\.\s+(?=[A-Z])"#, options: .regularExpression).map { String(s[..<$0.lowerBound]) } ?? s
    }
    private static func shortened(_ s: String, to length: Int) -> String {
        s.count <= length ? s : s.prefix(length).trimmingCharacters(in: .whitespaces) + "…"
    }
    /// Markdown marks off, and the "# iter-101 notes" heading dropped.
    private static func readable(_ s: String) -> String {
        var lines = s.components(separatedBy: "\n")
        if lines.first?.hasPrefix("# ") == true { lines.removeFirst() }
        return lines.map { $0.replacingOccurrences(of: #"^#{1,4}\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "") }
            .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
