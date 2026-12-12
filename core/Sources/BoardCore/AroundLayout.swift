import Foundation

/// "Around it": one thing in the middle, what it is tied to in a ring around it, and what those are tied to in an outer ring.
/// A fixed arrangement worked out from the web, not a physics run, so it is instant and the same every time.
public struct AroundLayout: Sendable {
    public struct Spot: Sendable, Equatable {
        public var id: String
        public var x: Double, y: Double
        /// Height of a pill, diameter of a round dot, side of a picture.
        public var size: Double
        /// Width of a decision or topic pill. For everything else the same as `size`.
        public var width: Double
        /// 0 for the middle, 1 for what touches it, 2 for what touches those.
        public var ring: Int
    }

    public var centre: String
    public var spots: [Spot]
    /// Lines between two things that are both shown.
    public var edges: [BoardGraph.Edge]
    /// Pictures left out so the ring stays readable.
    public var hidden: Int

    public func spot(_ id: String) -> Spot? { spots.first { $0.id == id } }

    /// How many of each kind of neighbour the first ring shows, and how many children each ring-one thing shows.
    static func firstRingCap(_ centre: BoardGraph.NodeKind) -> (kind: BoardGraph.NodeKind, count: Int)? {
        switch centre {
        case .round: (.picture, 30)
        case .decision: (.picture, 14)
        case .topic: (.decision, 18)
        default: nil
        }
    }

    static func rank(_ s: Status?) -> Int {
        switch s {
        case .locked: 0
        case .chosen: 1
        case .candidate, nil: 2
        case .superseded: 3
        }
    }

    /// Arranges the neighbourhood of `centre` inside a window of this size (in points). Nil if `centre` is not in the web.
    public static func compute(_ g: BoardGraph, centre: String, width w: Double, height h: Double) -> AroundLayout? {
        guard let cn = g.node(centre), w > 0, h > 0 else { return nil }
        let u = max(0.5, min(w, h) / 620)
        let cx = w / 2, cy = h / 2
        var spots: [Spot] = []
        var seen: Set<String> = [centre]

        func pill(_ n: BoardGraph.Node, _ limit: Double) -> Double { min(limit * u, (Double(n.title.count) * 6.6 + 26)) }
        func sorted(_ ns: [BoardGraph.Node]) -> [BoardGraph.Node] {
            ns.enumerated().sorted { a, b in
                let (ra, rb) = (rank(a.element.status), rank(b.element.status))
                return ra != rb ? ra < rb : a.offset < b.offset
            }.map(\.element)
        }
        func around(_ id: String) -> [BoardGraph.Node] { g.neighbours(of: id).map(\.node) }

        let centreSize: Double = cn.kind == .picture ? 130 * u : cn.kind == .round ? 70 * u : 34 * u
        spots.append(Spot(id: centre, x: cx, y: cy, size: centreSize,
                          width: cn.kind == .decision || cn.kind == .topic ? pill(cn, 300) : centreSize, ring: 0))

        // First ring: topic, round, decisions, pictures, in that order.
        var first = around(centre)
        var hidden = 0
        if let cap = firstRingCap(cn.kind) {
            let ofKind = sorted(first.filter { $0.kind == cap.kind })
            hidden = max(0, ofKind.count - cap.count)
            let keep = Set(ofKind.prefix(cap.count).map(\.id))
            first = first.filter { $0.kind != cap.kind || keep.contains($0.id) }
        }
        let order: [BoardGraph.NodeKind: Int] = [.topic: 0, .round: 1, .decision: 2, .picture: 3, .note: 4]
        var ring1: [BoardGraph.Node] = []
        for n in first where !seen.contains(n.id) { seen.insert(n.id); ring1.append(n) }
        ring1 = sorted(ring1).enumerated().sorted { a, b in
            let (ka, kb) = (order[a.element.kind] ?? 9, order[b.element.kind] ?? 9)
            return ka != kb ? ka < kb : a.offset < b.offset
        }.map(\.element)

        // Second ring: what each of those touches.
        var children: [String: [BoardGraph.Node]] = [:]
        for n in ring1 {
            var pool: [BoardGraph.Node] = []
            var limit = 0
            switch n.kind {
            case .round: pool = around(n.id).filter { $0.kind == .picture }; limit = 7
            case .decision: pool = around(n.id).filter { $0.kind == .picture }; limit = 6
            case .topic: pool = around(n.id).filter { $0.kind == .decision }; limit = 5
            default: break
            }
            let picked = Array(sorted(pool).filter { !seen.contains($0.id) }.prefix(limit))
            picked.forEach { seen.insert($0.id) }
            children[n.id] = picked
        }

        let weights = ring1.map { 1 + Double(min(children[$0.id]?.count ?? 0, 8)) * 0.55 }
        let total = weights.reduce(0, +)
        let many = ring1.count > 12
        let rx1 = w * (many ? 0.30 : 0.25), ry1 = h * (many ? 0.31 : 0.26)
        let pictureSize: Double = (ring1.count > 26 ? 44 : ring1.count > 18 ? 52 : ring1.count > 10 ? 62 : ring1.count > 6 ? 76 : 92) * u
        var angle = -Double.pi / 2
        for (i, n) in ring1.enumerated() {
            let sector = weights[i] / total * 2 * .pi, mid = angle + sector / 2
            angle += sector
            let size: Double = n.kind == .picture ? pictureSize : n.kind == .round ? 40 * u : 28 * u
            spots.append(Spot(id: n.id, x: cx + rx1 * cos(mid), y: cy + ry1 * sin(mid), size: size,
                              width: n.kind == .decision || n.kind == .topic ? pill(n, 160) : size, ring: 1))
            let kids = children[n.id] ?? []
            for (j, k) in kids.enumerated() {
                let a2 = kids.count == 1 ? mid : mid - sector * 0.42 + sector * 0.84 * Double(j) / Double(kids.count - 1)
                let alt = Double(j % 2) * 40 * u
                let X = cx + (rx1 + 135 * u + alt) * cos(a2), Y = cy + (ry1 + 105 * u + alt * 0.6) * sin(a2)
                let ks: Double = k.kind == .picture ? 52 * u : 26 * u
                let kw = k.kind == .decision ? pill(k, 150) : ks
                let mx = kw / 2 + 8, my = ks / 2 + 8
                spots.append(Spot(id: k.id, x: min(max(X, mx), w - mx), y: min(max(Y, my), h - my), size: ks, width: kw, ring: 2))
            }
        }

        let placed = Set(spots.map(\.id))
        let edges = g.edges.filter { placed.contains($0.from) && placed.contains($0.to) }
        return AroundLayout(centre: centre, spots: spots, edges: edges, hidden: hidden)
    }
}
