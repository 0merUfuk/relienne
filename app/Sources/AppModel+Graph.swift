import BoardCore
import SwiftUI

/// The web view: where the dots are, what is lit up, and what a click does.
extension AppModel {
    /// Unified structural + semantic signature of the board graph so all graph caches invalidate together.
    func computeGraphSignature(_ g: BoardGraph) -> Int {
        var hasher = Hasher()
        for n in g.nodes {
            hasher.combine(n.id)
            hasher.combine(n.kind)
            hasher.combine(n.status)
            hasher.combine(n.topic)
            hasher.combine(n.title)
            hasher.combine(n.round)
        }
        for e in g.edges {
            hasher.combine(e.from)
            hasher.combine(e.to)
            hasher.combine(e.kind)
            hasher.combine(e.label)
        }
        return hasher.finalize()
    }

    var currentGraphSignature: Int { computeGraphSignature(graph) }

    /// Lays the dots out again when the board graph changes.
    func arrangeGraph() {
        var sizes: [String: Int] = [:]
        for e in graph.edges where e.kind == .madeIn { sizes[e.from, default: 0] += 1 }
        graphRoundSize = sizes
        let signature = currentGraphSignature
        guard signature != graphSignature || (graphPositions.isEmpty && !graph.nodes.isEmpty) else { return }
        graphSignature = signature
        graphLayoutNumber += 1
        let mine = graphLayoutNumber, g = graph
        arranging = true
        Task {
            let layout = await Task.detached(priority: .userInitiated) { ConstellationLayout.compute(g) }.value
            guard mine == graphLayoutNumber else { return }
            constellationCache = (signature, layout)
            graphPositions = layout.positions.mapValues { CGPoint(x: $0.x / GraphLayout.worldScale, y: $0.y / GraphLayout.worldScale) }
            arranging = false
            if graphView == nil || graphPositions.isEmpty { fitGraph() }
            else if !graphMoved { fitGraph() }
        }
    }

    /// Cached constellation geometry (orbits, cluster membership, starburst spokes) for the current board graph.
    var constellation: ConstellationLayout {
        let sig = currentGraphSignature
        if let cached = constellationCache, cached.signature == sig { return cached.layout }
        let layout = ConstellationLayout.compute(graph)
        constellationCache = (sig, layout)
        return layout
    }

    /// IDs of items referenced by any active "Needs You" record so the constellation can draw a subtle pulse halo.
    var graphNeedIDs: Set<String> {
        let key = needs.map { "\($0.id):\($0.rev)" }
        if let cached = graphNeedIDsCache, cached.key == key { return cached.ids }
        var ids = Set<String>()
        for n in needs {
            ids.insert(n.id)
            if let ref = n["about"]?.stringValue { ids.insert(ref) }
            for ref in n["about"]?.arrayValue?.compactMap(\.stringValue) ?? [] { ids.insert(ref) }
            for ref in n["art"]?.arrayValue?.compactMap(\.stringValue) ?? [] { ids.insert(ref) }
            for ref in n["options"]?.arrayValue?.compactMap({ $0.objectValue?["art"]?.stringValue }) ?? [] { ids.insert(ref) }
        }
        graphNeedIDsCache = (key, ids)
        return ids
    }

    func fitGraph() {
        guard canvasSize.width > 0 else { return }
        let layout = constellation
        if !layout.positions.isEmpty {
            let xs = layout.positions.values.map(\.x)
            let ys = layout.positions.values.map(\.y)
            let orbitX = (layout.orbits.last ?? 240) * 1.04
            let orbitY = (layout.orbits.last ?? 240) * ConstellationLayout.orbitYScale * 1.04
            let minX = min(xs.min() ?? -orbitX, -orbitX)
            let maxX = max(xs.max() ?? orbitX, orbitX)
            let minY = min(ys.min() ?? -orbitY, -orbitY)
            let maxY = max(ys.max() ?? orbitY, orbitY)
            let w = max(maxX - minX, 1), h = max(maxY - minY, 1)
            let margin = 48.0
            let z = min((canvasSize.width - margin * 2) / w, (canvasSize.height - margin * 2) / h)
            let clamped = max(0.18, min(z, 1.8))
            let cx = (minX + maxX) / 2, cy = (minY + maxY) / 2
            graphView = CanvasView(zoom: clamped, offset: CGSize(width: canvasSize.width / 2 - cx * clamped, height: canvasSize.height / 2 - cy * clamped))
            graphMoved = false
            return
        }
        guard !graphPositions.isEmpty else { return }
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

    /// The dot being looked at, every dot in its parent Topic cluster, and every dot one line from it. Everything else dims.
    var graphFocus: Set<String>? {
        guard let id = graphHover ?? selection, graph.node(id) != nil else { return nil }
        let c = constellation
        var out = Set<String>([id])
        out.formUnion(graph.neighbours(of: id).map(\.node.id))
        if let cluster = c.clusterOf[id] {
            out.insert(cluster)
            for member in c.membersOf[cluster] ?? [] { out.insert(member) }
        }
        return out
    }

    /// The parent Topic hub ID of the currently hovered (or selected) node, for whole-cluster spotlight illumination.
    var graphHoverCluster: String? {
        guard let id = graphHover ?? selection else { return nil }
        return constellation.clusterOf[id]
    }

    /// Dots that fit the topic chosen in the sidebar and the words typed in Search. Nil when nothing is filtering.
    var graphMatches: Set<String>? {
        let words = Search.words(search)
        guard topic != nil || !words.isEmpty else { return nil }
        var out = Set<String>()
        for n in graph.nodes {
            if let t = topic, n.kind == .decision || n.kind == .picture, (n.topic ?? "Other") != t { continue }
            if let t = topic, n.kind == .topic, n.title != t { continue }
            if !words.isEmpty, n.kind != .round, n.kind != .topic, !(library.all[n.id].map { Search.matches($0, words) } ?? false) { continue }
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
    static func scale(_ zoom: Double) -> Double { min(2.4, max(0.85, zoom * 1.15)) }

    static func radius(_ n: BoardGraph.Node, zoom: Double, size roundSize: Int = 0) -> Double {
        let s = scale(zoom)
        switch n.kind {
        case .picture:
            switch n.status {
            case .locked: return 4.2 * s
            case .chosen: return 3.6 * s
            case .superseded: return 1.8 * s
            default: return 2.4 * s
            }
        case .round: return (3.2 + Double(min(roundSize, 40)) * 0.06) * s
        case .decision: return (n.status == .locked ? 6.2 : 4.8) * s
        case .topic: return 15 * s
        case .note: return 3.6 * s
        }
    }
    static func hitRadius(_ n: BoardGraph.Node, zoom: Double, size: Int = 0) -> Double { max(n.kind == .topic ? 20 : 9, radius(n, zoom: zoom, size: size) + 4) }
}

/// OpenRouter-inspired Constellation Space Map layout:
/// A central game hub surrounded by subtle elliptical concentric orbit rings,
/// topic hubs arranged evenly on orbits, and delicate radial starburst spokes to variable-sized satellite nodes.
struct ConstellationLayout: Sendable {
    static let orbitYScale: Double = 0.78
    static let goldenAngle: Double = 2.399963229728653

    struct Spoke: Sendable {
        var from: String
        var to: String
        var clusterID: String
        var primary: Bool
    }

    var positions: [String: CGPoint] = [:]
    var orbits: [Double] = []
    var clusterOf: [String: String] = [:]
    var membersOf: [String: [String]] = [:]
    var topicCounts: [String: Int] = [:]
    var spokes: [Spoke] = []

    static func compute(_ graph: BoardGraph) -> ConstellationLayout {
        var out = ConstellationLayout()
        guard !graph.nodes.isEmpty else { return out }

        var nodesByID: [String: BoardGraph.Node] = [:]
        for n in graph.nodes { nodesByID[n.id] = n }

        // Gather topic hubs (plus fallback "Other" cluster if any orphan node exists).
        let topicNodes = graph.nodes.filter { $0.kind == .topic }.sorted { $0.title < $1.title }
        var topicByTitle: [String: String] = [:]
        for t in topicNodes { topicByTitle[t.title] = t.id }
        let fallbackTopicID = topicByTitle["Other"] ?? topicNodes.first?.id

        // Map decisions -> topic hub, pictures -> primary decision.
        var decisionOfPicture: [String: String] = [:]
        var picturesOfDecision: [String: [String]] = [:]
        var decisionsOfTopic: [String: [String]] = [:]
        var picturesOfRound: [String: [String]] = [:]

        for e in graph.edges {
            switch e.kind {
            case .topic:
                decisionsOfTopic[e.from, default: []].append(e.to)
            case .decided:
                if decisionOfPicture[e.to] == nil { decisionOfPicture[e.to] = e.from }
                picturesOfDecision[e.from, default: []].append(e.to)
            case .madeIn:
                picturesOfRound[e.from, default: []].append(e.to)
            default:
                break
            }
        }

        // Assign every node to a parent Topic cluster.
        var topicMembers: [String: [String]] = [:]
        for t in topicNodes {
            out.clusterOf[t.id] = t.id
        }
        for n in graph.nodes where n.kind == .decision {
            let tid = n.topic.flatMap { topicByTitle[$0] } ?? fallbackTopicID
            if let tid { out.clusterOf[n.id] = tid; topicMembers[tid, default: []].append(n.id) }
        }
        for n in graph.nodes where n.kind == .picture {
            var tid: String?
            if let decID = decisionOfPicture[n.id] { tid = out.clusterOf[decID] }
            if tid == nil, let t = n.topic { tid = topicByTitle[t] }
            if tid == nil { tid = fallbackTopicID }
            if let tid { out.clusterOf[n.id] = tid; topicMembers[tid, default: []].append(n.id) }
        }
        for n in graph.nodes where n.kind == .round {
            var votes: [String: Int] = [:]
            for pid in picturesOfRound[n.id] ?? [] {
                if let tid = out.clusterOf[pid] { votes[tid, default: 0] += 1 }
            }
            let tid = votes.max(by: { a, b in a.value == b.value ? a.key > b.key : a.value < b.value })?.key ?? fallbackTopicID
            if let tid { out.clusterOf[n.id] = tid; topicMembers[tid, default: []].append(n.id) }
        }
        for n in graph.nodes where n.kind == .note {
            let neighbourTopic = graph.neighbours(of: n.id).compactMap { out.clusterOf[$0.node.id] }.first
            let tid = neighbourTopic ?? n.topic.flatMap { topicByTitle[$0] } ?? fallbackTopicID
            if let tid { out.clusterOf[n.id] = tid; topicMembers[tid, default: []].append(n.id) }
        }

        // Order topics largest-first so core topics occupy the inner/mid orbits cleanly.
        let orderedTopics = topicNodes.sorted {
            let ca = topicMembers[$0.id]?.count ?? 0
            let cb = topicMembers[$1.id]?.count ?? 0
            if ca != cb { return ca > cb }
            return $0.title < $1.title
        }

        let count = orderedTopics.count
        if count == 0 {
            out.orbits = [140, 240, 340]
            return out
        }

        // Assign topics to 2–3 calm concentric elliptical orbits.
        let ringRadii: [Double]
        if count <= 4 {
            ringRadii = [190, 300]
        } else if count <= 9 {
            ringRadii = [165, 295, 420]
        } else {
            ringRadii = [165, 285, 405, 520]
        }
        out.orbits = ringRadii

        // Split topics across rings so inner ring holds the flagship clusters with wide breathing room.
        var ringAssignments: [(topic: BoardGraph.Node, ring: Int)] = []
        for (i, t) in orderedTopics.enumerated() {
            let ring: Int
            if count <= 4 {
                ring = i < 2 ? 0 : 1
            } else if i < 3 {
                ring = 0
            } else if i < min(count, 8) {
                ring = 1
            } else if ringRadii.count > 3 && i < 14 {
                ring = 2
            } else {
                ring = ringRadii.count - 1
            }
            ringAssignments.append((t, ring))
        }

        var topicsInRing: [Int: [BoardGraph.Node]] = [:]
        for item in ringAssignments { topicsInRing[item.ring, default: []].append(item.topic) }

        for (ringIdx, topics) in topicsInRing {
            let baseR = ringRadii[ringIdx]
            let phaseOffset = Double(ringIdx) * 0.72 - 0.55
            for (idx, topic) in topics.enumerated() {
                let angle = phaseOffset + (2.0 * .pi * Double(idx)) / Double(max(topics.count, 1))
                // Gentle radial nudge keeps adjacent starbursts separated organically.
                let rJitter = (idx % 2 == 0 ? 1.0 : 1.08) * baseR
                let hubPos = CGPoint(x: cos(angle) * rJitter, y: sin(angle) * rJitter * orbitYScale)
                out.positions[topic.id] = hubPos

                let decisions = (decisionsOfTopic[topic.id] ?? []).sorted {
                    let la = nodesByID[$0]?.status == .locked ? 0 : 1
                    let lb = nodesByID[$1]?.status == .locked ? 0 : 1
                    return la == lb ? $0 < $1 : la < lb
                }
                let allMembers = topicMembers[topic.id] ?? []
                out.membersOf[topic.id] = allMembers
                out.topicCounts[topic.id] = allMembers.count

                // Compute starburst spread scaled gently with cluster size (capped so clusters stay crisp).
                var placed = Set<String>()
                let decCount = decisions.count
                let decBaseRadius = min(82.0, max(42.0, 34.0 + Double(decCount) * 3.8))

                for (di, decID) in decisions.enumerated() {
                    let decAngle = angle + (2.0 * .pi * Double(di)) / Double(max(decCount, 1)) + Double(di % 2) * 0.14
                    let decDist = decBaseRadius * (di % 2 == 0 ? 0.92 : 1.14)
                    let decPos = CGPoint(x: hubPos.x + cos(decAngle) * decDist, y: hubPos.y + sin(decAngle) * decDist * 0.88)
                    out.positions[decID] = decPos
                    placed.insert(decID)
                    out.spokes.append(Spoke(from: topic.id, to: decID, clusterID: topic.id, primary: true))

                    let pics = (picturesOfDecision[decID] ?? []).sorted()
                    for (pi, picID) in pics.enumerated() where !placed.contains(picID) {
                        let spread = sqrt(Double(pi + 1)) * 12.5 + 8.0
                        let pAngle = decAngle + Double(pi) * goldenAngle
                        out.positions[picID] = CGPoint(x: decPos.x + cos(pAngle) * spread, y: decPos.y + sin(pAngle) * spread * 0.9)
                        placed.insert(picID)
                        out.spokes.append(Spoke(from: decID, to: picID, clusterID: topic.id, primary: false))
                    }
                }

                // Remaining satellites in this cluster (unlinked pictures, rounds, notes) fan around the hub organically
                // using a normalized Fibonacci sunflower distribution so large clusters form an even galaxy instead of a hard ring.
                let extras = allMembers.filter { !placed.contains($0) }.sorted()
                let totalExtras = max(extras.count, 1)
                let maxRoundR = min(114.0, max(62.0, 42.0 + Double(totalExtras) * 0.68))
                let maxExtraR = min(124.0, max(72.0, 48.0 + Double(totalExtras) * 0.72))
                for (ei, eid) in extras.enumerated() {
                    let isRound = nodesByID[eid]?.kind == .round
                    let frac = sqrt(Double(ei + 1) / Double(totalExtras))
                    let dist = isRound
                        ? 34.0 + (maxRoundR - 34.0) * frac
                        : 40.0 + (maxExtraR - 40.0) * frac
                    let eAngle = angle + Double(ei) * goldenAngle + 0.4
                    out.positions[eid] = CGPoint(x: hubPos.x + cos(eAngle) * dist, y: hubPos.y + sin(eAngle) * dist * 0.86)
                    placed.insert(eid)
                    out.spokes.append(Spoke(from: topic.id, to: eid, clusterID: topic.id, primary: isRound))
                }
            }
        }

        // Keep an extra calm outer orbit ring framing the outer clusters.
        if let last = ringRadii.last {
            out.orbits.append(last + 115)
        }
        return out
    }
}
