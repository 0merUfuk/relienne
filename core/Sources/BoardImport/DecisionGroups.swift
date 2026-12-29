import BoardCore
import Foundation

/// A group of waiting decisions shown together in review (either likely duplicates or one topic).
public struct DecisionGroup: Sendable, Equatable, Identifiable {
    public var id: String
    public var label: String
    public var topic: String
    public var isLikelyDuplicate: Bool
    /// Why these items were grouped when `isLikelyDuplicate` is true.
    public var reason: String?
    /// Clearest and newest first; the first item is the suggested keeper.
    public var decisions: [DecisionPlan]

    public init(id: String, label: String, topic: String, isLikelyDuplicate: Bool, reason: String? = nil, decisions: [DecisionPlan]) {
        self.id = id; self.label = label; self.topic = topic; self.isLikelyDuplicate = isLikelyDuplicate; self.reason = reason; self.decisions = decisions
    }
}

/// Groups pending decisions so likely duplicates sit together and unrelated ones are organized by topic.
public enum DecisionGrouping {
    private static let stopWords: Set<String> = [
        "the", "a", "an", "of", "in", "on", "for", "to", "and", "or", "is", "are", "with", "from", "by", "at", "as",
        "into", "this", "that", "it", "not", "yet", "be", "was", "were", "across", "only", "more", "some", "also",
        "owner", "owners", "lead", "leads", "approved", "locked", "chosen", "picked", "decision", "decided",
        "look", "looks", "proposal", "ideas", "idea", "plan", "made", "shown", "judged", "accepted", "rejected",
        "first", "second", "version", "test", "new", "old", "all", "game", "yes", "no", "style", "direction",
        "part", "parts", "step", "round", "build", "built", "files", "file", "pictures", "picture", "views", "view",
        "check", "status", "set", "sets", "work", "starts", "start", "now", "next", "same", "still", "will", "would",
        "should", "may", "can", "about", "there", "here", "after", "before", "when", "what", "how", "one", "two",
    ]

    public static func group(_ decisions: [DecisionPlan]) -> [DecisionGroup] {
        guard !decisions.isEmpty else { return [] }
        let n = decisions.count
        var parent = Array(0..<n)
        var reasons: [String: String] = [:]

        func find(_ x: Int) -> Int {
            var r = x
            while parent[r] != r { r = parent[r] }
            var c = x
            while parent[c] != r {
                let next = parent[c]
                parent[c] = r
                c = next
            }
            return r
        }
        func union(_ a: Int, _ b: Int, reason: String) {
            let ra = find(a), rb = find(b)
            guard ra != rb else { return }
            let root = min(ra, rb), other = max(ra, rb)
            parent[other] = root
            reasons["\(root)"] = pickReason(reasons["\(root)"], reasons["\(other)"], reason)
        }

        let tokenSets = decisions.map { significantTokens($0.title) }
        let pickSets = decisions.map { Set($0.picks) }
        let normTitles = decisions.map { normalizedCoreTitle($0.title) }

        for i in 0..<n {
            for j in (i + 1)..<n {
                if let why = duplicateReason(
                    a: decisions[i], b: decisions[j],
                    tokensA: tokenSets[i], tokensB: tokenSets[j],
                    picksA: pickSets[i], picksB: pickSets[j],
                    normA: normTitles[i], normB: normTitles[j]
                ) {
                    union(i, j, reason: why)
                }
            }
        }

        var buckets: [Int: [DecisionPlan]] = [:]
        for i in 0..<n { buckets[find(i), default: []].append(decisions[i]) }

        var duplicateGroups: [DecisionGroup] = []
        var singletons: [DecisionPlan] = []
        for (root, list) in buckets {
            if list.count >= 2 {
                let ordered = list.sorted(by: bestFirst)
                let lead = ordered[0]
                let iter = lead.iteration.flatMap { it in ordered.allSatisfy({ $0.iteration == it }) ? it : nil }
                let subject = shortSubject(lead.title)
                let label = iter.map { "\($0) · \(subject)" } ?? subject
                duplicateGroups.append(DecisionGroup(
                    id: "dup-\(ordered.map(\.id).sorted().joined(separator: "-").prefix(32))",
                    label: label,
                    topic: lead.topic,
                    isLikelyDuplicate: true,
                    reason: reasons["\(root)"] ?? "Similar subject",
                    decisions: ordered
                ))
            } else {
                singletons.append(list[0])
            }
        }
        duplicateGroups.sort {
            ($0.decisions.first?.date ?? "", $0.decisions.count, $0.label) > ($1.decisions.first?.date ?? "", $1.decisions.count, $1.label)
        }

        let byTopic = Dictionary(grouping: singletons, by: \.topic)
        let topicNames = Library.topicOrder.filter { byTopic[$0] != nil } + byTopic.keys.filter { !Library.topicOrder.contains($0) }.sorted()
        let topicGroups = topicNames.map { topic in
            DecisionGroup(
                id: "topic-" + topic.lowercased().replacingOccurrences(of: " ", with: "-"),
                label: topic,
                topic: topic,
                isLikelyDuplicate: false,
                reason: nil,
                decisions: (byTopic[topic] ?? []).sorted(by: bestFirst)
            )
        }
        return duplicateGroups + topicGroups
    }

    private static func duplicateReason(
        a: DecisionPlan, b: DecisionPlan,
        tokensA: Set<String>, tokensB: Set<String>,
        picksA: Set<String>, picksB: Set<String>,
        normA: String, normB: String
    ) -> String? {
        if !picksA.isEmpty && !picksB.isEmpty && !picksA.isDisjoint(with: picksB) {
            return "Same pictures"
        }
        if !normA.isEmpty && normA == normB {
            return a.title.caseInsensitiveCompare(b.title) == .orderedSame ? "Same title" : "Same subject"
        }
        let shared = tokensA.intersection(tokensB)
        if let it = a.iteration, it == b.iteration, (a.date != nil && a.date == b.date) || !shared.isEmpty {
            return "Same round (\(it))"
        }
        if shared.count >= 2 {
            let unionCount = tokensA.union(tokensB).count
            let jaccard = Double(shared.count) / Double(max(unionCount, 1))
            if jaccard >= 0.45 {
                return "Similar title"
            }
        }
        return nil
    }

    private static func pickReason(_ old: String?, _ other: String?, _ next: String) -> String {
        let rank: (String) -> Int = {
            if $0.hasPrefix("Same pictures") { return 0 }
            if $0.hasPrefix("Same title") { return 1 }
            if $0.hasPrefix("Same round") { return 2 }
            return 3
        }
        return [old, other, next].compactMap { $0 }.min { rank($0) < rank($1) } ?? next
    }

    static func significantTokens(_ title: String) -> Set<String> {
        let cleaned = title.lowercased().replacingOccurrences(of: #"[^a-z0-9\s]"#, with: " ", options: .regularExpression)
        return Set(cleaned.split(whereSeparator: \.isWhitespace).map(String.init).filter { $0.count >= 3 && !stopWords.contains($0) })
    }

    static func normalizedCoreTitle(_ title: String) -> String {
        significantTokens(title).sorted().joined(separator: " ")
    }

    private static func shortSubject(_ title: String) -> String {
        let trimmed = title.replacingOccurrences(of: #"\s*:\s*(approved|locked|chosen|not accepted|the lead's proposal.*)$"#,
                                                 with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #",\s*(the lead's proposal.*|the lead's plan.*|softer .*)$"#,
                                  with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? title : trimmed
    }

    private static func bestFirst(_ a: DecisionPlan, _ b: DecisionPlan) -> Bool {
        func score(_ d: DecisionPlan) -> Int {
            var s = 0
            if d.isClear { s += 4 }
            if !d.picks.isEmpty { s += 3 }
            if d.status == .locked { s += 2 }
            if d.quote != nil { s += 1 }
            return s
        }
        let sa = score(a), sb = score(b)
        if sa != sb { return sa > sb }
        return (a.date ?? "", a.iteration ?? "", a.sourceLine) > (b.date ?? "", b.iteration ?? "", b.sourceLine)
    }
}
