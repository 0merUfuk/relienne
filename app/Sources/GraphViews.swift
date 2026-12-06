import BoardCore
import SwiftUI

/// The whole board as a web: a dot for every picture, round, decision and topic, and a line wherever two of them touch.
struct GraphScreen: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool
    @State private var panStart: CanvasView?
    @State private var pinchStart: CanvasView?
    @State private var hoverPoint: CGPoint = .zero

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                Canvas { context, size in draw(context, size) }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard hypot(value.translation.width, value.translation.height) > 4 else { return }
                            let start = panStart ?? model.canvasView
                            panStart = start
                            model.setCanvasView(start.panned(by: value.translation))
                        }
                        .onEnded { value in
                            if hypot(value.translation.width, value.translation.height) <= 4 { model.clickGraph(model.graphNode(at: value.startLocation)) }
                            panStart = nil
                        })
                    .simultaneousGesture(MagnifyGesture()
                        .onChanged { value in
                            let start = pinchStart ?? model.canvasView
                            pinchStart = start
                            model.setCanvasView(start.zoomed(to: start.zoom * value.magnification, around: value.startLocation))
                        }
                        .onEnded { _ in pinchStart = nil })
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let point):
                            hoverPoint = point
                            let hit = model.graphNode(at: point)
                            if hit != model.graphHover { model.graphHover = hit }
                        case .ended: if model.graphHover != nil { model.graphHover = nil }
                        }
                    }
                if model.arranging && model.graphPositions.isEmpty {
                    VStack(spacing: 10) {
                        ProgressView().controlSize(.large)
                        Text("Arranging the board…").font(Theme.fact).foregroundStyle(.secondary)
                    }.frame(width: proxy.size.width, height: proxy.size.height)
                }
                if let id = model.graphHover, let node = model.graph.node(id), let p = model.graphPoint(id) {
                    Tooltip(node: node, size: model.graphRoundSize[id] ?? 0)
                        .position(tooltipPosition(model.canvasView.screen(p), in: proxy.size))
                        .allowsHitTesting(false)
                }
                HStack(alignment: .bottom) {
                    Legend()
                    Spacer(minLength: 12)
                    ZoomControl()
                }
                .padding(14)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipped()
            .background(ScrollCatcher { delta, point, zooming in
                if zooming { model.zoom(to: model.canvasView.zoom * (1 + delta.height * 0.01), around: point) }
                else { model.setCanvasView(model.canvasView.panned(by: delta)) }
            })
            .onChange(of: proxy.size, initial: true) { _, size in
                let first = model.canvasSize == .zero
                model.canvasSize = size
                if first || model.graphView == nil { model.fitGraph() }
            }
        }
        .focusable().focused($focused).focusEffectDisabled()
        .onAppear { focused = true; model.fitGraph() }
        .onKeyPress(.escape) { model.selection = nil; model.graphHover = nil; return .handled }
    }

    private func tooltipPosition(_ screen: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(x: min(max(screen.x + 20, 120), size.width - 120), y: min(max(screen.y - 30, 30), size.height - 70))
    }

    // MARK: drawing

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        let view = model.canvasView
        let focus = model.graphFocus, matches = model.graphMatches
        let selected = model.selection, hovering = model.graphHover != nil
        func alpha(_ id: String, _ kind: BoardGraph.NodeKind) -> Double {
            var a = 1.0
            if let focus, !focus.contains(id) { a = hovering ? 0.14 : 0.45 }
            if let matches, !matches.contains(id), kind != .round { a = min(a, 0.1) }
            return a
        }
        func point(_ id: String) -> CGPoint? { model.graphPoint(id).map(view.screen) }
        let visible = CGRect(origin: .zero, size: size).insetBy(dx: -40, dy: -40)

        // Lines first.
        for e in model.graph.edges {
            guard let a = point(e.from), let b = point(e.to), visible.contains(a) || visible.contains(b) else { continue }
            let lit = focus.map { $0.contains(e.from) && $0.contains(e.to) } ?? true
            var path = Path(); path.move(to: a); path.addLine(to: b)
            let faded = lit ? 1.0 : (hovering ? 0.12 : 0.4)
            switch e.kind {
            case .decided: context.stroke(path, with: .color(Theme.accent.opacity(0.9 * faded)), lineWidth: 1.4)
            case .topic: context.stroke(path, with: .color(Theme.accent.opacity(0.28 * faded)), lineWidth: 0.8)
            case .nextRound: context.stroke(path, with: .color(.primary.opacity(0.13 * faded)), lineWidth: 0.7)
            case .madeIn: context.stroke(path, with: .color(.secondary.opacity(0.22 * faded)), lineWidth: 0.5)
            case .replaces, .drawn:
                context.stroke(path, with: .color(Theme.accent.opacity(faded)), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            }
        }
        // Dots: small ones first, so the big ones lie on top.
        for n in model.graph.nodes.sorted(by: { $0.kind > $1.kind }) {
            guard let p = point(n.id), visible.contains(p) else { continue }
            let r = GraphStyle.radius(n, zoom: view.zoom, size: model.graphRoundSize[n.id] ?? 0)
            let a = alpha(n.id, n.kind), isSelected = n.id == selected
            let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
            switch n.kind {
            case .picture:
                let color: Color = n.status == .candidate || n.status == nil ? .secondary : (n.status == .superseded ? .secondary.opacity(0.5) : Theme.accent)
                context.fill(Path(ellipseIn: rect), with: .color(color.opacity(a * (n.status == .candidate ? 0.8 : 1))))
                if n.status == .locked { context.stroke(Path(ellipseIn: rect), with: .color(.primary.opacity(a)), lineWidth: 0.9) }
            case .round:
                context.fill(Path(ellipseIn: rect), with: .color(Theme.wall.opacity(a)))
                context.stroke(Path(ellipseIn: rect), with: .color(.primary.opacity(0.7 * a)), lineWidth: 1.1)
            case .decision:
                context.fill(Path(ellipseIn: rect), with: .color(Theme.accent.opacity(a)))
                context.stroke(Path(ellipseIn: rect), with: .color((n.status == .locked ? Color.primary : Theme.wall).opacity(a)), lineWidth: n.status == .locked ? 1.6 : 1)
            case .topic:
                context.fill(Path(roundedRect: rect, cornerRadius: r * 0.35), with: .color(Theme.accent.opacity(0.25 * a)))
                context.stroke(Path(roundedRect: rect, cornerRadius: r * 0.35), with: .color(Theme.accent.opacity(a)), lineWidth: 1.4)
            case .note:
                context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(.yellow.opacity(a)))
            }
            if isSelected { context.stroke(Path(ellipseIn: rect.insetBy(dx: -4, dy: -4)), with: .color(.primary), lineWidth: 2) }
        }
        // Words.
        for n in model.graph.nodes {
            guard let p = point(n.id), visible.contains(p) else { continue }
            let a = alpha(n.id, n.kind)
            let r = GraphStyle.radius(n, zoom: view.zoom, size: model.graphRoundSize[n.id] ?? 0)
            var label: String?, anchor = UnitPoint.leading, at = CGPoint(x: p.x + r + 4, y: p.y), bold = false
            let isSelected = n.id == selected
            switch n.kind {
            case .topic: label = n.title; anchor = .bottom; at = CGPoint(x: p.x, y: p.y - r - 3); bold = true
            case .decision where n.status == .locked || view.zoom > 1.1 || isSelected: label = String(n.title.prefix(view.zoom > 1.1 ? 48 : 26))
            case .round where (model.graphRoundSize[n.id] ?? 0) >= 24 || isSelected:
                label = "R\(Int(n.id.drop { !$0.isNumber }) ?? 0) · \(model.graphRoundSize[n.id] ?? 0)"; anchor = .bottom; at = CGPoint(x: p.x, y: p.y - r - 3)
            case .picture where view.zoom > 1.6 || isSelected: label = String(n.title.prefix(30))
            default: break
            }
            guard let label else { continue }
            var text = Text(label).font(.system(size: bold ? 12 : 10.5, weight: bold ? .bold : .regular))
            text = text.foregroundColor(n.kind == .decision ? Theme.accentText : .primary)
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: Theme.wall, radius: 2.5, x: 0, y: 0, blendMode: .normal, options: []))
                layer.opacity = a
                layer.draw(text, at: at, anchor: anchor)
            }
        }
    }
}

private struct Tooltip: View {
    let node: BoardGraph.Node
    let size: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(node.title.replacingOccurrences(of: "\n", with: " ")).font(.system(size: 12, weight: .semibold)).lineLimit(2)
            Text(detail).font(Theme.fact).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .frame(maxWidth: 240, alignment: .leading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 10))
    }
    private var detail: String {
        switch node.kind {
        case .picture: "Picture" + (node.status.map { " · \($0.rawValue)" } ?? "") + (node.round.map { " · round \(Int($0.drop { !$0.isNumber }) ?? 0)" } ?? "")
        case .round: "Round · \(size) pictures"
        case .decision: "Decision" + (node.status.map { " · \($0.rawValue)" } ?? "") + (node.topic.map { " · \($0)" } ?? "")
        case .topic: "Topic · click to filter"
        case .note: "Note"
        }
    }
}

private struct Legend: View {
    var body: some View {
        HStack(spacing: 14) {
            item(Circle().fill(.secondary).frame(width: 6, height: 6), "picture")
            item(Circle().fill(Theme.accent).frame(width: 8, height: 8), "decision")
            item(Circle().strokeBorder(.primary.opacity(0.7), lineWidth: 1.2).frame(width: 9, height: 9), "round")
            item(RoundedRectangle(cornerRadius: 3).fill(Theme.accent.opacity(0.3)).overlay(RoundedRectangle(cornerRadius: 3).stroke(Theme.accent)).frame(width: 9, height: 9), "topic")
        }
        .font(.system(size: 11.5)).foregroundStyle(.secondary)
        .padding(.horizontal, 14).frame(height: 32)
        .glassEffect(.regular, in: Capsule())
    }
    private func item<V: View>(_ shape: V, _ name: String) -> some View { HStack(spacing: 5) { shape; Text(name) } }
}
