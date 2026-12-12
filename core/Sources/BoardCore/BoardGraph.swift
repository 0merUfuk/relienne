import Foundation

/// The board seen as a web: pictures, rounds, decisions and topics as dots, and the ways they touch as lines.
/// Worked out from the stored records, so it can be tested without any drawing. Nothing here writes anything.
public struct BoardGraph: Sendable {
    public enum NodeKind: String, Sendable, CaseIterable, Comparable {
        case topic, decision, round, picture, note
        public static func < (a: NodeKind, b: NodeKind) -> Bool { a.order < b.order }
        private var order: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    }

    public struct Node: Sendable, Equatable {
        public var id: String
        public var kind: NodeKind
        public var title: String
        public var topic: String?
        public var status: Status?
        /// For a picture: the round it was made in.
        public var round: String?
        public var date: String?
    }

    public enum EdgeKind: String, Sendable, CaseIterable {
        /// A round and a picture made in it. Worked out, never stored.
        case madeIn
        /// A decision and a picture it is about. Stored on the decision.
        case decided
        /// A round and the one after it. Worked out from the order of rounds.
        case nextRound
        /// A topic and a decision under it. Worked out.
        case topic
        /// "Replace With Another": the new one points at the old one. Stored as a connection.
        case replaces
        /// A line somebody drew, with their words on it. Stored as a connection.
        case drawn
    }

    public struct Edge: Sendable, Hashable {
        public var from: String, to: String
        public var kind: EdgeKind
        public var label: String
        /// The stored connection this line comes from. Empty for lines that are worked out.
        public var linkID: String?
        /// True when somebody (you or a session) put it there, false when it is only worked out.
        public var isRecorded: Bool { linkID != nil || kind == .decided }
    }

    public struct Summary: Sendable, Equatable {
        public var pictures = 0, rounds = 0, decisions = 0, topics = 0, notes = 0
        public var edges: [EdgeKind: Int] = [:]
        public var decisionsWithPictures = 0
        public var picturesInDecisions = 0
    }

    public let nodes: [Node]
    public let edges: [Edge]
    private let index: [String: Int]
    private let around: [String: [Int]]

    public init(items: [Record], links: [Record]) {
        let live = items.filter { !$0.isArchived }
        var nodes: [Node] = []

        // Rounds in order, so "the next round" is the next one in the list.
        let rounds = live.filter { $0.type == .iteration }
            .sorted { (Self.number($0.id), $0.id) < (Self.number($1.id), $1.id) }
        let roundIDs = Set(rounds.map(\.id))

        for r in live {
            guard let type = r.type else { continue }
            switch type {
            case .art:
                nodes.append(Node(id: r.id, kind: .picture, title: r.title, topic: r.topic, status: r.status,
                                  round: r["iteration"]?.stringValue.flatMap { roundIDs.contains($0) ? $0 : nil }, date: nil))
            case .iteration:
                nodes.append(Node(id: r.id, kind: .round, title: r.title, topic: nil, status: nil, round: r.id, date: r["date"]?.stringValue))
            case .decision:
                nodes.append(Node(id: r.id, kind: .decision, title: r.title, topic: r.topic ?? "Other", status: r.status, round: nil,
                                  date: r["decidedOn"]?.stringValue))
            case .note, .need: break
            }
        }
        let topics = Set(nodes.filter { $0.kind == .decision }.compactMap(\.topic))
        for t in topics { nodes.append(Node(id: Self.topicID(t), kind: .topic, title: t, topic: t, status: nil, round: nil, date: nil)) }

        var edgeSet = Set<Edge>()
        func add(_ from: String, _ to: String, _ kind: EdgeKind, label: String = "", linkID: String? = nil) {
            edgeSet.insert(Edge(from: from, to: to, kind: kind, label: label, linkID: linkID))
        }
        let pictureIDs = Set(nodes.filter { $0.kind == .picture }.map(\.id))

        for p in nodes where p.kind == .picture { if let r = p.round { add(r, p.id, .madeIn) } }
        for r in rounds {
            for a in r["art"]?.arrayValue?.compactMap(\.stringValue) ?? [] where pictureIDs.contains(a) { add(r.id, a, .madeIn) }
        }
        for (a, b) in zip(rounds, rounds.dropFirst()) { add(a.id, b.id, .nextRound) }
        for d in live where d.type == .decision {
            add(Self.topicID(d.topic ?? "Other"), d.id, .topic)
            for a in Library.artIDs(d) where pictureIDs.contains(a) { add(d.id, a, .decided) }
        }

        // Stored connections. A line to a note brings the note in, so it isn't left dangling.
        let known = Set(nodes.map(\.id))
        let notes = Dictionary(live.filter { $0.type == .note }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var wanted = Set<String>()
        for l in links where !l.isArchived {
            guard let s = LinkState(l) else { continue }
            let ok = { (id: String) in known.contains(id) || notes[id] != nil }
            guard ok(s.from), ok(s.to), s.from != s.to else { continue }
            wanted.insert(s.from); wanted.insert(s.to)
            add(s.from, s.to, s.label == "replaces" ? .replaces : .drawn, label: s.label, linkID: l.id)
        }
        for id in wanted where !known.contains(id) { if let n = notes[id] {
            nodes.append(Node(id: n.id, kind: .note, title: n.title, topic: n.topic, status: nil, round: nil, date: nil))
        } }

        self.nodes = nodes.sorted { ($0.kind, $0.id) < ($1.kind, $1.id) }
        self.edges = edgeSet.sorted { ($0.kind.rawValue, $0.from, $0.to, $0.linkID ?? "") < ($1.kind.rawValue, $1.from, $1.to, $1.linkID ?? "") }
        let index = Dictionary(self.nodes.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        var around: [String: [Int]] = [:]
        for (i, e) in self.edges.enumerated() {
            around[e.from, default: []].append(i)
            around[e.to, default: []].append(i)
        }
        self.index = index
        self.around = around
    }

    public static func topicID(_ topic: String) -> String { "topic:\(topic)" }

    static func number(_ id: String) -> Int { Int(id.drop { !$0.isNumber }) ?? Int.max }

    public func node(_ id: String) -> Node? { index[id].map { nodes[$0] } }

    /// Everything one line away from `id`, with the line that joins them.
    public func neighbours(of id: String) -> [(node: Node, edge: Edge)] {
        (around[id] ?? []).compactMap { i in
            let e = edges[i]
            return node(e.from == id ? e.to : e.from).map { ($0, e) }
        }
    }

    public var summary: Summary {
        var s = Summary()
        for n in nodes {
            switch n.kind {
            case .picture: s.pictures += 1
            case .round: s.rounds += 1
            case .decision: s.decisions += 1
            case .topic: s.topics += 1
            case .note: s.notes += 1
            }
        }
        for e in edges { s.edges[e.kind, default: 0] += 1 }
        let decided = edges.filter { $0.kind == .decided }
        s.decisionsWithPictures = Set(decided.map(\.from)).count
        s.picturesInDecisions = Set(decided.map(\.to)).count
        return s
    }
}

extension Workspace {
    /// The board as a web. Read only.
    public func graph() throws -> BoardGraph {
        BoardGraph(items: try find(Query(includeArchived: true)), links: links())
    }
}
