import Foundation

/// "Outline": topics down the left, each one's decisions beside it, and each decision's pictures in a row.
/// Laid out top to bottom in points; the window scrolls it.
public struct OutlineLayout: Sendable {
    public struct Caption: Sendable, Equatable {
        public var text: String
        public var x: Double, y: Double
    }

    public var spots: [AroundLayout.Spot]
    public var edges: [BoardGraph.Edge]
    /// The round name beside a row, and "+ n more" lines.
    public var captions: [Caption]
    public var width: Double, height: Double
    /// How many topics are laid out.
    public var topics: Int

    static let topicX = 20.0, decisionX = 240.0, pictureX = 620.0
    static let pitch = 64.0, pictureSide = 56.0, maxPictures = 8
    static let tallRow = 72.0, flatRow = 40.0, gap = 28.0

    /// The outline of one topic, or of every topic (a few rows each) when `topic` is nil.
    public static func compute(_ g: BoardGraph, topic: String?) -> OutlineLayout {
        var spots: [AroundLayout.Spot] = [], captions: [Caption] = []
        var placed = Set<String>()
        var y = 16.0
        let cap = topic == nil ? 5 : Int.max

        func pill(_ n: BoardGraph.Node, _ limit: Double) -> Double { min(limit, Double(n.title.count) * 8.2 + 36) }
        func pictures(of id: String) -> [BoardGraph.Node] {
            g.neighbours(of: id).map(\.node).filter { $0.kind == .picture }.sorted {
                let (a, b) = (AroundLayout.rank($0.status), AroundLayout.rank($1.status))
                return a != b ? a < b : $0.id < $1.id
            }
        }

        var topics = g.nodes.filter { $0.kind == .topic }
        if let topic { topics = topics.filter { $0.title == topic } }
        func decisions(_ t: BoardGraph.Node) -> [BoardGraph.Node] {
            g.neighbours(of: t.id).map(\.node).filter { $0.kind == .decision }.sorted { a, b in
                let (pa, pb) = (pictures(of: a.id).count > 0, pictures(of: b.id).count > 0)
                if pa != pb { return pa }
                let (la, lb) = (a.status == .locked, b.status == .locked)
                return la != lb ? la : a.id < b.id
            }
        }
        if topic == nil {
            let score = Dictionary(uniqueKeysWithValues: topics.map { t in (t.id, decisions(t).filter { !pictures(of: $0.id).isEmpty }.count) })
            topics.sort { score[$0.id]! != score[$1.id]! ? score[$0.id]! > score[$1.id]! : $0.title < $1.title }
        }

        for t in topics {
            let all = decisions(t), shown = Array(all.prefix(cap))
            let top = y
            for d in shown {
                let pics = Array(pictures(of: d.id).prefix(maxPictures))
                let h = pics.isEmpty ? flatRow : tallRow, cy = y + h / 2, w = pill(d, 340)
                spots.append(.init(id: d.id, x: decisionX + w / 2, y: cy, size: 30, width: w, ring: 1)); placed.insert(d.id)
                for (i, p) in pics.enumerated() where !placed.contains(p.id) {
                    spots.append(.init(id: p.id, x: pictureX + Double(i) * pitch + pictureSide / 2, y: cy, size: pictureSide, width: pictureSide, ring: 1))
                    placed.insert(p.id)
                }
                if let first = pics.first, let round = first.round {
                    let n = Int(round.drop { !$0.isNumber }) ?? 0
                    captions.append(Caption(text: "Round \(n)", x: pictureX + Double(pics.count) * pitch + 6, y: cy))
                }
                y += h
            }
            if all.count > shown.count {
                captions.append(Caption(text: "+ \(all.count - shown.count) more decisions: choose \(t.title) in the sidebar to see all", x: decisionX, y: y + 16))
                y += 32
            }
            if all.isEmpty { y += flatRow }
            let tw = pill(t, 200), ty = (top + max(y - (all.count > shown.count ? 32 : 0), top + flatRow)) / 2
            spots.append(.init(id: t.id, x: topicX + tw / 2, y: ty, size: 34, width: tw, ring: 0))
            y += gap
        }
        if topic != nil, !spots.contains(where: { $0.id.hasPrefix("art") || g.node($0.id)?.kind == .picture }) {
            captions.append(Caption(text: "None of this topic's decisions has pictures named yet.", x: pictureX, y: 36))
        }
        let ids = Set(spots.map(\.id))
        let edges = g.edges.filter { ($0.kind == .topic || $0.kind == .decided) && ids.contains($0.from) && ids.contains($0.to) }
        return OutlineLayout(spots: spots, edges: edges, captions: captions,
                             width: pictureX + Double(maxPictures) * pitch + 90, height: y, topics: topics.count)
    }
}
