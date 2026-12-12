import BoardCore
import Foundation

/// Reads one iteration folder's notes.
enum Notes {
    struct Parsed: Equatable {
        var title: String
        var date: String?
        var summary: String?
    }

    /// "# iter-85 notes — the washer: rest, sweep (2026-11-28)" → "The washer: rest, sweep"
    static func subtitle(ofHeading line: String) -> String? {
        guard line.hasPrefix("#") else { return nil }
        guard let m = Text.first(#"^#+\s*(?:iter(?:ation)?[- ]?\d+)\s*(?:notes|prompts)?\s*(?:[—–:-]\s*)?(.*)$"#, line, options: [.caseInsensitive]) else {
            let t = Text.plain(String(line.drop { $0 == "#" }))
            return t.isEmpty ? nil : t
        }
        var t = Text.plain(m[1] ?? "")
        t = t.replacingOccurrences(of: #"\s*\(20\d\d-\d\d-\d\d\)\s*$"#, with: "", options: .regularExpression)
        if ["", "notes", "prompts"].contains(t.lowercased()) { return nil }
        return Text.sentenceCase(t)
    }

    static func parse(folder: URL, number: Int) -> Parsed {
        func read(_ name: String) -> String? { try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8) }
        let notes = read("_notes.md"), prompt = read("_prompt.md"), readme = read("README.md")
        let documents = [notes, prompt, readme].compactMap { $0 }
        let title = documents.lazy.compactMap { $0.split(separator: "\n").first.flatMap { subtitle(ofHeading: String($0)) } }.first
        let dateLine = documents.lazy.compactMap { d -> String? in
            let lines = d.split(separator: "\n").map(String.init)
            return lines.first { $0.hasPrefix("**Date") }.flatMap(Text.date) ?? lines.first.flatMap(Text.date)
        }.first
        let summary = notes?.split(separator: "\n").map(String.init)
            .first { Text.has(#"^\*\*(purpose|contents|goal)"#, $0) }
            .map { Text.plain($0.replacingOccurrences(of: #"^\*\*[^*]+\*\*:?\s*"#, with: "", options: .regularExpression)) }
        return Parsed(title: title ?? "Round \(number)", date: dateLine, summary: summary?.isEmpty == false ? Text.sentenceCase(summary!) : nil)
    }
}

/// Reads "**Decision (owner, DATE[, "words"]):** …" lines, the most precise records there are.
enum DecisionLine {
    struct Parsed: Equatable {
        var date: String
        var quote: String?
        var body: String
        var status: Status
        /// File names (without extension) the sentence says are locked or chosen.
        var picks: [String]
        var doubt: String?
    }

    static func parse(_ line: String, files: [String]) -> Parsed? {
        guard let m = Text.first(#"^(?:[-*]\s*)?\*\*(?:owner )?decision \(owner,\s*(20\d\d-\d\d-\d\d)(?:,\s*["“]([^"”]+)["”])?[^)]*\):?\*\*:?\s*(.+)$"#, line, options: [.caseInsensitive]),
              let date = m[1], let body = m[3] else { return nil }
        let locked = Text.has(#"\block(ed)?\b|look target"#, body)
        let stems = files.map { ($0 as NSString).deletingPathExtension }
        let (picks, doubt) = pictures(in: body, stems: stems)
        return Parsed(date: date, quote: m[2], body: Text.plain(body), status: locked ? .locked : .chosen, picks: picks, doubt: doubt)
    }

    /// Only the sentence that makes the decision is read, and every name in it must match exactly one picture.
    static func pictures(in body: String, stems: [String]) -> ([String], String?) {
        let unclear = "I couldn't tell which pictures it means"
        // Sentences end at ". " before a capital or a backtick, so "02 v2." stays whole.
        let sentences = body.replacingOccurrences(of: #"(?<=\.)\s+(?=[A-Z0-9`])"#, with: "\u{1}", options: .regularExpression).split(separator: "\u{1}").map(String.init)
        let verb = #"\block(?:ed)?\b|look target|\bchosen\b|\bpicked\b"#
        guard let sentence = sentences.first(where: { Text.has(verb, $0) }),
              let range = sentence.range(of: verb, options: [.regularExpression, .caseInsensitive]) else { return ([], unclear) }
        // "…are locked: A, B" lists after the colon; "A and B are locked" lists before the verb.
        let after = String(sentence[range.upperBound...])
        let listAfter = after.range(of: ":").map { String(after[$0.upperBound...]) }
        var span = String(sentence[..<range.lowerBound])
        if tokens(span).isEmpty, let listAfter { span = listAfter }
        if Text.has(#"\b\d\d\s*[–-]\s*\d\d\b"#, span) { return ([], "it names a range of pictures, which I don't expand") }
        let found = tokens(span)
        guard !found.isEmpty else { return ([], unclear) }
        var picks: [String] = []
        for token in found {
            let hits = stems.filter { stem in
                if stem == token.name + (token.version.map { "--v\($0)" } ?? "") { return true }
                let isSecond = Text.has(#"--v[2-9]$"#, stem)
                let base = stem.replacingOccurrences(of: #"--v\d$"#, with: "", options: .regularExpression)
                guard base == token.name || base.hasPrefix(token.name + "-") else { return false }
                if let v = token.version, v > 1 { return stem.hasSuffix("--v\(v)") }
                return !isSecond
            }
            guard hits.count == 1 else { return ([], hits.isEmpty ? "it names \"\(token.name)\", which matches no picture" : "\"\(token.name)\" matches more than one picture") }
            if !picks.contains(hits[0]) { picks.append(hits[0]) }
        }
        return (picks, nil)
    }

    struct Token: Equatable { var name: String; var version: Int? }

    /// "01, 02 v2 and `07-brush-onebuild.png`" or "N1 v1 + N2 v2" or "P1-sea-half--v2".
    static func tokens(_ s: String) -> [Token] {
        let backticked = Text.matches(#"`([^`]+?)\.(?:png|jpg|jpeg|webp)`"#, s).compactMap { $0[1] }
        if !backticked.isEmpty {
            return backticked.map { name in
                if let m = Text.first(#"^(.*)--v(\d)$"#, name) { return Token(name: m[1]!, version: Int(m[2]!)) }
                return Token(name: name, version: nil)
            }
        }
        return Text.matches(#"(?<![\w/.-])((?:[A-Z]\d{1,2}|\d{2})(?:-[a-z][a-z0-9]*(?:-[a-z0-9]+)*)?)(?:--v(\d)| v(\d))?(?![\w-])"#, s).map { m in
            Token(name: m[1]!, version: (m[2] ?? m[3]).flatMap { Int($0) })
        }
    }
}
