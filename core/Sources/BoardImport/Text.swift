import Foundation

/// Small, strict text helpers. When something doesn't match, the importer says so instead of guessing.
enum Text {
    static func matches(_ pattern: String, _ s: String, options: NSRegularExpression.Options = []) -> [[String?]] {
        let re = try! NSRegularExpression(pattern: pattern, options: options)
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? nil : ns.substring(with: m.range(at: $0)) }
        }
    }
    static func first(_ pattern: String, _ s: String, options: NSRegularExpression.Options = []) -> [String?]? { matches(pattern, s, options: options).first }
    static func has(_ pattern: String, _ s: String) -> Bool { first(pattern, s, options: [.caseInsensitive]) != nil }

    static func date(_ s: String) -> String? { first(#"20\d\d-[01]\d-[0-3]\d"#, s)?[0] }
    static func page(_ s: String) -> String? {
        first(#"https://claude\.ai/(?:code/)?artifact/[A-Za-z0-9-]+"#, s)?[0]
    }
    static func iteration(_ s: String) -> String? { first(#"\biter-(\d{2,3})\b"#, s)?[0] }

    static func plain(_ s: String) -> String {
        s.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "").trimmingCharacters(in: .whitespaces)
    }
    /// A quoted line as the owner reads it: without list or heading marks and bold marks.
    static func quoted(_ line: String) -> String {
        plain(line.replacingOccurrences(of: #"^\s*(?:[-*]\s+|#{1,6}\s+)"#, with: "", options: .regularExpression))
    }
    static func sentenceCase(_ s: String) -> String { s.isEmpty ? s : s.prefix(1).uppercased() + s.dropFirst() }

    /// The text inside the parenthesis that starts at `open`, allowing nested parentheses.
    static func parenthesis(_ s: String, from open: String.Index) -> (inner: String, after: String.Index)? {
        var depth = 0, i = open
        while i < s.endIndex {
            if s[i] == "(" { depth += 1 }
            if s[i] == ")" { depth -= 1; if depth == 0 { return (String(s[s.index(after: open)..<i]), s.index(after: i)) } }
            i = s.index(after: i)
        }
        return nil
    }

    static func topic(_ s: String) -> String {
        let rules: [(String, String)] = [
            ("HUD & UI", #"\bhud\b|\bui\b|screen layout|panel|lettering|accent colou?r|gauge|moodboard|game board|clean and glass|clear and glass|tool information|mock-?ups for the held"#),
            ("Tools", #"washer|squeegee|spray|cloth|brush|\btools?\b|bucket|polish|drying"#),
            ("Platform", #"platform|cradle|roof track|control box"#),
            ("Characters", #"character|player|crow\b|workers?\b|pose|hand model"#),
            ("Environment", #"environment|horizon|time of day|weather|panorama|backdrop|city|sea\b|sunset|morning|light sets?|fog|skyline|sky\b"#),
            ("Tower", #"tower|facade|façade|glass|lobby|crown|building|floor|window|bay\b"#),
        ]
        return rules.first { has($0.1, s) }?.0 ?? "Other"
    }
}
