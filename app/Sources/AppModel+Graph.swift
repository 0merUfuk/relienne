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
        graphMoved = false
    }

    /// Where a dot is on the canvas, in canvas points.
    func graphPoint(_ id: String) -> CGPoint? {
        graphPositions[id].map { CGPoint(x: $0.x * GraphLayout.worldScale, y: $0.y * GraphLayout.worldScale) }
    }

    /// Around it: the selected thing with what it touches, once there is a window to arrange it in. Nil shows the whole board.
    var aroundLayout: AroundLayout? {
        guard inGraph, graphLook == .auto || graphLook == .around, let id = selection, graph.node(id) != nil, canvasSize.width > 0 else { return nil }
        let size = aroundFrame
        let key = "\(id)|\(Int(size.width))x\(Int(size.height))|\(graphSignature)"
        if let c = aroundCache, c.key == key { return c.layout }
        let layout = AroundLayout.compute(graph, centre: id, width: size.width, height: size.height)
        aroundCache = (key, layout)
        return layout
    }
    var inAround: Bool { aroundLayout != nil }

    /// Outline: with a topic chosen and nothing selected, that topic's decisions and their pictures in tidy rows.
    var outlineLayout: OutlineLayout? {
        guard inGraph, aroundLayout == nil, canvasSize.width > 0 else { return nil }
        let chosen: String?
        switch graphLook {
        case .auto: guard let topic else { return nil }; chosen = topic
        // Asked for by hand: the chosen topic, else the topic of the selected thing, else every topic.
        case .outline: chosen = topic ?? selection.flatMap { graph.node($0)?.topic }
        case .overview, .around: return nil
        }
        let key = "\(chosen ?? "*")|\(graphSignature)"
        if let c = outlineCache, c.key == key { return c.layout }
        let layout = OutlineLayout.compute(graph, topic: chosen)
        outlineCache = (key, layout)
        return layout
    }
    var inOutline: Bool { outlineLayout != nil }
    var outlineHome: CanvasView {
        guard let o = outlineLayout else { return CanvasView() }
        let z = min(1, max(canvasSize.width - 40, 100) / o.width)
        return CanvasView(zoom: z, offset: CGSize(width: max(20, (canvasSize.width - o.width * z) / 2), height: 56))
    }

    /// Whatever arrangement is showing instead of the whole-board constellation, if any.
    var webLook: WebLook? {
        if let a = aroundLayout { return WebLook(id: "around:\(a.centre)", spots: a.spots, edges: a.edges, captions: [], hidden: a.hidden, outline: false) }
        if let o = outlineLayout { return WebLook(id: "outline:\(topic ?? selection ?? "*")", spots: o.spots, edges: o.edges, captions: o.captions, hidden: 0, outline: true) }
        return nil
    }

    /// Why the look picked by hand can't be shown yet, if it can't.
    var lookHint: String? {
        switch graphLook {
        case .around where selection == nil || graph.node(selection ?? "") == nil: "Around it needs something selected. Click a dot."
        default: nil
        }
    }

    // MARK: joining two dots

    /// Pictures, rounds, decisions and notes can be joined. A topic is only a heading.
    func graphLinkable(_ id: String) -> Bool { graph.node(id).map { $0.kind != .topic } ?? false }

    /// The two dots to join have been picked: ask for the words.
    func beginGraphLink(_ from: String, _ to: String) {
        guard from != to, graphLinkable(from), graphLinkable(to) else { return }
        if graph.edges.contains(where: { ($0.kind == .drawn || $0.kind == .replaces) && $0.from == from && $0.to == to }) {
            showToast("Already joined that way", canUndo: false); return
        }
        graphLinkBox = GraphLinkBox(from: from, to: to)
    }

    func saveGraphLink(label: String, undo: UndoManager?) {
        guard let box = graphLinkBox else { return }
        graphLinkBox = nil
        let words = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let state = LinkState(from: box.from, to: box.to, label: words)
        guard change([.link(Self.newID("link"), from: nil, to: state)], on: boardID ?? "", name: "Join", undo: undo) else { return }
        func name(_ id: String) -> String { String((graph.node(id)?.title ?? id).replacingOccurrences(of: "\n", with: " ").prefix(28)) }
        showToast("Joined “\(name(box.from))” → “\(name(box.to))”" + (words.isEmpty ? "" : " · \(words)"))
    }

    func showToast(_ text: String, canUndo: Bool = true) {
        let toast = GraphToast(text: text, canUndo: canUndo)
        graphToast = toast
        Task { try? await Task.sleep(for: .seconds(7)); if graphToast?.id == toast.id { graphToast = nil } }
    }

    /// The web read again from what is on disk, after a join or an undo.
    func refreshGraph() {
        guard let ws = workspace else { return }
        graph = BoardGraph(items: Array(library.all.values), links: ws.links())
        arrangeGraph()
    }

    /// Esc and the back button: first the selection, then the topic.
    func stepBack() {
        if selection != nil { selection = nil; marked = [] }
        else if topic != nil { sidebar = .everything }
        else if graphLook != .auto { graphLook = .auto }
    }
    /// Room for the arrangement: the window less the strip at the bottom for the key and zoom, and the bar at the top.
    var aroundFrame: CGSize { CGSize(width: canvasSize.width, height: max(canvasSize.height - 130, 200)) }
    var aroundHome: CanvasView { CanvasView(zoom: 1, offset: CGSize(width: 0, height: 50)) }

    /// Where a dot is in the window, whichever look is showing. Nil if it isn't shown.
    func graphScreen(_ id: String) -> CGPoint? {
        if let look = webLook { return look.spots.first { $0.id == id }.map { canvasView.screen(CGPoint(x: $0.x, y: $0.y)) } }
        return graphPoint(id).map(canvasView.screen)
    }

    /// The thing under a point in the window, if any.
    func graphNode(at point: CGPoint) -> String? {
        if let look = webLook {
            let view = canvasView
            var best: (id: String, area: Double)?
            for s in look.spots {
                let c = view.screen(CGPoint(x: s.x, y: s.y)), w = max(s.width * view.zoom, 14), h = max(s.size * view.zoom, 14)
                guard abs(point.x - c.x) <= w / 2, abs(point.y - c.y) <= h / 2 else { continue }
                if best == nil || w * h < best!.area { best = (s.id, w * h) }
            }
            return best?.id
        }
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
        graphLinkBox = nil
        guard let id else { selection = nil; marked = []; return }
        if let node = graph.node(id), node.kind == .topic {
            sidebar = topic == node.title ? .everything : .topic(node.title)
            selection = nil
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

/// A line dragged from one dot onto another, waiting for its words.
struct GraphLinkBox: Equatable { var from: String; var to: String; var label = "" }

/// A short note at the bottom of the Graph with a way to take the last thing back.
struct GraphToast: Equatable { var id = UUID(); var text: String; var canUndo = true }

/// One arrangement of part of the board, in canvas points: what to draw and where.
struct WebLook {
    var id: String
    var spots: [AroundLayout.Spot]
    var edges: [BoardGraph.Edge]
    var captions: [OutlineLayout.Caption]
    var hidden: Int
    /// Lines drawn as curves and decisions in bigger type.
    var outline: Bool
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
