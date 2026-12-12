import Foundation

/// The notes sessions write for each other, one dated line each: "- 2026-12-07 lead: …".
public enum SessionNotes {
    public struct Line: Sendable, Equatable {
        public let date: String
        public let text: String
    }

    /// The newest lines first.
    public static func latest(in file: URL, limit: Int = 15) -> [Line] {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
        return parse(text, limit: limit)
    }

    static func parse(_ text: String, limit: Int) -> [Line] {
        let lines = text.components(separatedBy: "\n").enumerated().compactMap { number, line -> (Int, Line)? in
            guard let m = Text.first(#"^\s*[-*]\s+(20\d\d-\d\d-\d\d)[,:]?\s+(.+)$"#, line) else { return nil }
            return (number, Line(date: m[1]!, text: m[2]!.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")))
        }
        // By day; within a day, the line written further down is the later one.
        return lines.sorted { ($0.1.date, $0.0) > ($1.1.date, $1.0) }.prefix(limit).map(\.1)
    }
}
