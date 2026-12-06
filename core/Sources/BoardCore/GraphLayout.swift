import CoreGraphics
import Foundation

/// Where each dot of the web sits. A spring layout: lines pull their ends together, dots push each other apart.
/// The same board always gives the same picture. When the board changes a little, pass the old places as `previous`
/// and the dots that were already there stay about where they were, so the picture doesn't jump.
public enum GraphLayout {
    /// Layout units × this = canvas points.
    public static let worldScale = 3.0

    private static func charge(_ k: BoardGraph.NodeKind) -> Double {
        switch k { case .topic: 30; case .decision: 9; case .round: 6; case .note: 6; case .picture: 1 }
    }
    private static func spring(_ k: BoardGraph.EdgeKind) -> (length: Double, strength: Double) {
        switch k {
        case .madeIn: (13, 0.35)
        case .decided: (38, 0.06)
        case .topic: (46, 0.05)
        case .nextRound: (44, 0.03)
        case .replaces, .drawn: (60, 0.02)
        }
    }

    public static func compute(_ g: BoardGraph, previous: [String: CGPoint] = [:]) -> [String: CGPoint] {
        let n = g.nodes.count
        guard n > 0 else { return [:] }
        var index: [String: Int] = [:]
        for (i, node) in g.nodes.enumerated() { index[node.id] = i }
        var x = [Double](repeating: 0, count: n), y = x, vx = x, vy = x
        let c = g.nodes.map { charge($0.kind) }
        let q = c.map { $0.squareRoot() }
        var seed: UInt32 = 7
        func random() -> Double { seed = seed &* 1664525 &+ 1013904223; return Double(seed) / 4294967296 }
        let warm = !previous.isEmpty
        var placed = [Bool](repeating: false, count: n)
        for (i, node) in g.nodes.enumerated() {
            let a = random() * 6.283, d = 40 + random() * 220
            if let p = previous[node.id] { x[i] = Double(p.x); y[i] = Double(p.y); placed[i] = true }
            else { x[i] = cos(a) * d; y[i] = sin(a) * d }
        }
        // A new dot starts beside the dots it touches that were already there.
        if warm {
            for (i, node) in g.nodes.enumerated() where !placed[i] {
                let near = g.neighbours(of: node.id).compactMap { index[$0.node.id] }.filter { placed[$0] }
                if !near.isEmpty {
                    x[i] = near.map { x[$0] }.reduce(0, +) / Double(near.count) + (random() - 0.5) * 30
                    y[i] = near.map { y[$0] }.reduce(0, +) / Double(near.count) + (random() - 0.5) * 30
                }
            }
        }
        struct Spring { var a: Int, b: Int, length: Double, strength: Double }
        let springs = g.edges.compactMap { e -> Spring? in
            guard let a = index[e.from], let b = index[e.to] else { return nil }
            let s = spring(e.kind); return Spring(a: a, b: b, length: s.length, strength: s.strength)
        }
        let rounds = warm ? 140 : 420
        run(n: n, x: &x, y: &y, vx: &vx, vy: &vy, c: c, q: q, springs: springs.map { ($0.a, $0.b, $0.length, $0.strength) }, rounds: rounds, warm: warm)
        var out: [String: CGPoint] = [:]
        for (i, node) in g.nodes.enumerated() { out[node.id] = CGPoint(x: x[i], y: y[i]) }
        return out
    }

    private static let cell = 150.0
    @inline(__always) private static func key(_ x: Double, _ y: Double) -> Int {
        Int((x / cell).rounded(.down)) &* 100_003 &+ Int((y / cell).rounded(.down))
    }

    @_optimize(speed)
    private static func run(n: Int, x: inout [Double], y: inout [Double], vx: inout [Double], vy: inout [Double],
                            c: [Double], q: [Double], springs: [(Int, Int, Double, Double)], rounds: Int, warm: Bool) {
        x.withUnsafeMutableBufferPointer { x in y.withUnsafeMutableBufferPointer { y in
        vx.withUnsafeMutableBufferPointer { vx in vy.withUnsafeMutableBufferPointer { vy in
        c.withUnsafeBufferPointer { c in q.withUnsafeBufferPointer { q in
            for it in 0..<rounds {
                let cool = warm ? 0.35 * (1 - Double(it) / Double(rounds + 20)) : 1 - Double(it) / 460
                // Only dots within a short distance push each other: bucket them into squares first.
                var cells: [Int: [Int]] = [:]
                cells.reserveCapacity(n)
                for i in 0..<n { cells[key(x[i], y[i]), default: []].append(i) }
                for i in 0..<n {
                    let cx = Int((x[i] / cell).rounded(.down)), cy = Int((y[i] / cell).rounded(.down))
                    for gx in (cx - 1)...(cx + 1) { for gy in (cy - 1)...(cy + 1) {
                        guard let bucket = cells[gx &* 100_003 &+ gy] else { continue }
                        for j in bucket where j > i {
                            var dx = x[i] - x[j], dy = y[i] - y[j]
                            let d2 = dx * dx + dy * dy + 0.5
                            if d2 > cell * cell { continue }
                            let f = c[i] * c[j] > 1 ? q[i] * q[j] * 20 : 26
                            let inv = f / d2
                            dx *= inv; dy *= inv
                            vx[i] += dx; vy[i] += dy; vx[j] -= dx; vy[j] -= dy
                        }
                    } }
                }
                for (a, b, length, strength) in springs {
                    var dx = x[b] - x[a], dy = y[b] - y[a]
                    let d = (dx * dx + dy * dy).squareRoot() + 0.01
                    let f = strength * (d - length) / d
                    dx *= f; dy *= f
                    vx[a] += dx; vy[a] += dy; vx[b] -= dx; vy[b] -= dy
                }
                for i in 0..<n {
                    vx[i] -= x[i] * 0.0032; vy[i] -= y[i] * 0.0046
                    x[i] += max(-12, min(12, vx[i])) * cool
                    y[i] += max(-12, min(12, vy[i])) * cool
                    vx[i] *= 0.55; vy[i] *= 0.55
                }
            }
        } } } } } }
    }

    /// The part of the picture that holds nearly everything, in canvas points: a few far strays don't shrink the rest.
    public static func bounds(of positions: [String: CGPoint]) -> CGRect {
        guard positions.count > 2 else { return CGRect(x: -300, y: -200, width: 600, height: 400) }
        let xs = positions.values.map(\.x).sorted(), ys = positions.values.map(\.y).sorted()
        let lo = Int(Double(xs.count) * 0.01), hi = min(xs.count - 1, Int(Double(xs.count) * 0.99))
        let s = CGFloat(worldScale)
        return CGRect(x: xs[lo] * s, y: ys[lo] * s, width: max(1, (xs[hi] - xs[lo]) * s), height: max(1, (ys[hi] - ys[lo]) * s))
    }

    /// Zoom and offset that show `bounds` centred in a window of `size`, with some room round the edge.
    public static func fit(_ bounds: CGRect, in size: CGSize, margin: Double = 40) -> CanvasView {
        guard size.width > 0, size.height > 0 else { return CanvasView() }
        let zoom = min(max(min((size.width - 2 * margin) / bounds.width, (size.height - 2 * margin) / bounds.height), CanvasView.minZoom), CanvasView.maxZoom)
        return CanvasView(zoom: zoom, offset: CGSize(width: size.width / 2 - bounds.midX * zoom, height: size.height / 2 - bounds.midY * zoom))
    }
}
