import BoardCore
import SwiftUI

/// The web view: where the dots are, what is lit up, and what a click does.
extension AppModel {
    /// Lays the dots out again when the shape of the board changed (a dot or line came or went). Not for a new status or title.
    func arrangeGraph() {
        var sizes: [String: Int] = [:]
        for e in graph.edges where e.kind == .madeIn { sizes[e.from, default: 0] += 1 }
        graphRoundSize = sizes
        var hasher = Hasher()
        for n in graph.nodes { hasher.combine(n.id) }
        for e in graph.edges { hasher.combine(e.from); hasher.combine(e.to); hasher.combine(e.kind) }
        let signature = hasher.finalize()
        guard signature != graphSignature || (graphPositions.isEmpty && !graph.nodes.isEmpty) else { return }
        graphSignature = signature
        graphLayoutNumber += 1
        let mine = graphLayoutNumber, g = graph, previous = graphPositions
        arranging = true
        Task {
            let positions = await Task.detached(priority: .userInitiated) { GraphLayout.compute(g, previous: previous) }.value
            guard mine == graphLayoutNumber else { return }
            graphPositions = positions
            arranging = false
            if graphView == nil || previous.isEmpty { fitGraph() }
        }
    }

    func fitGraph() {
        guard canvasSize.width > 0, !graphPositions.isEmpty else { return }
        graphView = GraphLayout.fit(GraphLayout.bounds(of: graphPositions), in: canvasSize, margin: 56)
    }

    /// Where a dot is on the canvas, in canvas points.
    func graphPoint(_ id: String) -> CGPoint? {
        graphPositions[id].map { CGPoint(x: $0.x * GraphLayout.worldScale, y: $0.y * GraphLayout.worldScale) }
    }

    /// The dot nearest a point in the window, if one is close enough to mean it.
    func graphNode(at point: CGPoint) -> String? {
        let view = canvasView
        var best: (id: String, score: Double)?
        for n in graph.nodes {
            guard let p = graphPoint(n.id) else { continue }
            let s = view.screen(p), reach = GraphStyle.hitRadius(n, zoom: view.zoom, size: graphRoundSize[n.id] ?? 0)
            let d = hypot(s.x - point.x, s.y - point.y)
            if d <= reach, best == nil || d / reach < best!.score { best = (n.id, d / reach) }
        }
        return best?.id
    }

    /// What a click on a dot does: pictures, rounds and decisions are shown in the inspector; a topic filters the web.
    func clickGraph(_ id: String?) {
        guard let id else { selection = nil; marked = []; return }
        if let node = graph.node(id), node.kind == .topic {
            sidebar = topic == node.title ? .everything : .topic(node.title)
            return
        }
        if library.all[id] != nil { selection = id }
    }

    /// The dot being looked at and every dot one line from it. Everything else dims.
    var graphFocus: Set<String>? {
        guard let id = graphHover ?? selection, graph.node(id) != nil else { return nil }
        return Set([id] + graph.neighbours(of: id).map(\.node.id))
    }

    /// Dots that fit the topic chosen in the sidebar and the words typed in Search. Nil when nothing is filtering.
    var graphMatches: Set<String>? {
        let words = search.trimmingCharacters(in: .whitespaces)
        guard topic != nil || !words.isEmpty else { return nil }
        var out = Set<String>()
        for n in graph.nodes {
            if let t = topic, n.kind == .decision || n.kind == .picture, (n.topic ?? "Other") != t { continue }
            if let t = topic, n.kind == .topic, n.title != t { continue }
            if !words.isEmpty, n.kind != .round, n.kind != .topic, !n.title.localizedCaseInsensitiveContains(words) { continue }
            out.insert(n.id)
        }
        return out
    }
}

/// How the dots look. One place, so the picture and the hit test agree.
enum GraphStyle {
    /// Dots grow a little as you zoom in, up to a point.
    static func scale(_ zoom: Double) -> Double { min(3, max(0.9, zoom * 2)) }

    static func radius(_ n: BoardGraph.Node, zoom: Double, size roundSize: Int = 0) -> Double {
        let s = scale(zoom)
        switch n.kind {
        case .picture: return 2.2 * s
        case .round: return (3.4 + Double(min(roundSize, 40)) * 0.07) * s
        case .decision: return 5.4 * s
        case .topic: return 11 * s
        case .note: return 4 * s
        }
    }
    static func hitRadius(_ n: BoardGraph.Node, zoom: Double, size: Int = 0) -> Double { max(8, radius(n, zoom: zoom, size: size) + 3) }
}
