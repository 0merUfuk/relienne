import BoardCore
import Foundation

/// Reads the direction log. Only two shapes count as clear; anything else that looks like a decision is shown for review.
enum Log {
    struct Entry: Equatable {
        var title: String
        var date: String?
        var quote: String?
        var page: String?
        var iteration: String?
        var status: Status
        var line: Int
        var text: String
        var doubt: String?
    }

    static func parse(_ log: String) -> [Entry] {
        var section = ""
        return log.split(separator: "\n", omittingEmptySubsequences: false).map(String.init).enumerated().compactMap { index, line in
            if line.hasPrefix("## ") { section = Text.plain(String(line.dropFirst(3))) }
            guard var e = entry(line, number: index + 1) else { return nil }
            // A bullet called just "Locked" means nothing alone, so it borrows its section's name.
            if Text.has(#"^(locked|decided|decision|chosen|approved)$"#, e.title), !section.isEmpty {
                let name = section.replacingOccurrences(of: #"^Step [\d.]+(?: (?:revised|decided))?\s*[—–:-]\s*"#, with: "", options: .regularExpression)
                    .replacingOccurrences(of: #"\s*\(20\d\d-\d\d-\d\d\)\s*$"#, with: "", options: .regularExpression)
                e.title = "\(name): \(e.title.lowercased())"
            }
            return e
        }
    }

    static func entry(_ line: String, number: Int) -> Entry? {
        // "## Step 7 decided — Water gauge: A (2026-11-29)"
        if let m = Text.first(#"^##\s+.*\bdecided\b\s*[—–:-]\s*(.+?)\s*\((20\d\d-\d\d-\d\d)\)\s*$"#, line, options: [.caseInsensitive]) {
            return finish(Entry(title: Text.plain(m[1]!), date: m[2], quote: nil, page: nil, iteration: nil, status: .chosen, line: number, text: line, doubt: nil))
        }
        // Only headline bullets (no indent) that start with a bold title.
        guard line.hasPrefix("- **"), let close = line.range(of: "**", range: line.index(line.startIndex, offsetBy: 4)..<line.endIndex) else { return nil }
        let title = Text.plain(String(line[line.index(line.startIndex, offsetBy: 4)..<close.lowerBound]))
            .trimmingCharacters(in: CharacterSet(charactersIn: ":,. "))
        // "Owner" / "Owner's view" bullets are commentary under a heading, not decisions of their own.
        let commentary = Text.has(#"^(owner('s [a-z ]+)?|review|open calls?|consequence.*|method|lesson.*|work this needs|weather)$"#, title)
        var rest = String(line[close.upperBound...]).trimmingCharacters(in: .whitespaces)
        if rest.hasPrefix(":") { rest = String(rest.dropFirst()).trimmingCharacters(in: .whitespaces) }
        var strict: String?
        if rest.hasPrefix("(owner"), let p = Text.parenthesis(rest, from: rest.startIndex) { strict = p.inner }
        if let inner = strict, let date = Text.date(inner), !commentary {
            let quote = Text.first(#"^owner,\s*20\d\d-\d\d-\d\d\s*[:,]\s*["“]([^"”]+)["”]"#, inner)?[1] ?? nil
            return finish(Entry(title: title, date: date, quote: quote, page: Text.page(line), iteration: Text.iteration(line),
                                status: Text.has(#"\block(ed)?\b"#, title) ? .locked : .chosen, line: number, text: line, doubt: nil))
        }
        guard Text.has(#"\b(owner|chose|chosen|locked|approved)\b"#, line), !commentary else { return nil }
        return Entry(title: String(title.prefix(90)), date: Text.date(line), quote: nil, page: Text.page(line), iteration: Text.iteration(line),
                     status: Text.has(#"\block(ed)?\b"#, title) ? .locked : .chosen, line: number, text: line,
                     doubt: "it isn't written as \"(owner, date)\", so I'm not sure it's a decision")
    }

    private static func finish(_ e: Entry) -> Entry {
        var e = e
        if Text.has(#"supersede|replaces|replaced|rejected|was dropped"#, e.text) { e.doubt = "it mentions replacing or rejecting something" }
        return e
    }
}
