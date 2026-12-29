import BoardCore
import SwiftUI

/// The whole board as a web: a dot for every picture, round, decision and topic, and a line wherever two of them touch.
struct GraphScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var focused: Bool
    @State private var panStart: CanvasView?
    @State private var pinchStart: CanvasView?
    @State private var hoverPoint: CGPoint = .zero
    @State private var dragMode = DragMode.undecided
    @State private var rubber: Rubber?
    @Environment(\.undoManager) private var undo

    private enum DragMode { case undecided, pan, link }
    /// A line being dragged from one dot, and the dot it would land on.
    private struct Rubber { var from: String; var point: CGPoint; var target: String? }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                constellationBackdrop(size: proxy.size)
                    .opacity(model.webLook == nil ? 1 : 0)
                    .allowsHitTesting(false)
                TimelineView(.animation(minimumInterval: 0.08, paused: model.webLook != nil || model.graphNeedIDs.isEmpty)) { timeline in
                    let pulse = 0.5 + 0.5 * sin(timeline.date.timeIntervalSinceReferenceDate * 2.4)
                    Canvas { context, size in draw(context, size, pulse: pulse) }
                }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .opacity(model.webLook == nil ? 1 : 0)
                    .animation(.smooth(duration: 0.35), value: model.webLook == nil)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard hypot(value.translation.width, value.translation.height) > 4 else { return }
                            // A drag that starts on a dot draws a line to join it to another; one that starts on empty space moves the board.
                            if dragMode == .undecided {
                                if let from = model.graphNode(at: value.startLocation), model.graphLinkable(from) {
                                    dragMode = .link; rubber = Rubber(from: from, point: value.location, target: nil)
                                } else { dragMode = .pan }
                            }
                            if dragMode == .link {
                                guard var r = rubber else { return }
                                r.point = value.location
                                let hit = model.graphNode(at: value.location)
                                r.target = hit.flatMap { $0 != r.from && model.graphLinkable($0) ? $0 : nil }
                                rubber = r
                            } else {
                                let start = panStart ?? model.canvasView
                                panStart = start
                                model.setCanvasView(start.panned(by: value.translation))
                            }
                        }
                        .onEnded { value in
                            if dragMode == .link { if let r = rubber, let to = r.target { model.beginGraphLink(r.from, to) } }
                            else if hypot(value.translation.width, value.translation.height) <= 4 { model.clickGraph(model.graphNode(at: value.startLocation)) }
                            dragMode = .undecided; rubber = nil; panStart = nil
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
                if let look = model.webLook {
                    AroundScene(look: look, view: model.canvasView)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                        .allowsHitTesting(false)
                    Button { model.stepBack() } label: {
                        Label(model.selection != nil && model.topic != nil ? "Back to \(model.topic ?? "")" : "Whole board", systemImage: "chevron.left")
                            .labelStyle(BackLabel(iconOnly: proxy.size.width < 700))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(colorScheme == .dark ? Color.white : Color.black)
                    }
                    .buttonStyle(.plain).padding(.horizontal, proxy.size.width < 700 ? 10 : 14).frame(height: 32)
                    .background(Theme.wall.opacity(0.84), in: Capsule())
                    .glassEffect(.regular.interactive(), in: Capsule())
                    .padding(14)
                    .help("Back to the whole board (Esc)")
                }
                if rubber != nil || model.graphLinkBox != nil { joinPreview(in: proxy.size) }
                if let box = model.graphLinkBox, let _ = model.graphScreen(box.from), let b = model.graphScreen(box.to) {
                    // Beside the dot you dropped on, so the two pictures stay in sight.
                    let halfW = min(130.0, proxy.size.width / 2)
                    let halfH = min(140.0, proxy.size.height / 2)
                    let right = b.x + 80 + 236 < proxy.size.width || b.x < proxy.size.width / 2
                    GraphLinkForm(box: box)
                        .position(x: min(max(right ? b.x + 80 + 118 : b.x - 80 - 118, halfW), proxy.size.width - halfW), y: min(max(b.y, halfH), proxy.size.height - halfH))
                }
                if let toast = model.graphToast {
                    HStack(spacing: 12) {
                        Text(toast.text).font(.system(size: 12.5)).lineLimit(1)
                        if toast.canUndo {
                            Button("Undo") { undo?.undo(); model.graphToast = nil }.buttonStyle(.plain).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.accentText)
                        }
                    }
                    .padding(.horizontal, 16).frame(height: 36).glassEffect(.regular, in: Capsule())
                    .position(x: proxy.size.width / 2, y: proxy.size.height - 86)
                }
                if let id = model.graphHover, id != model.selection || model.webLook == nil, rubber == nil, let node = model.graph.node(id), let p = model.graphScreen(id) {
                    Tooltip(node: node, size: model.graphRoundSize[id] ?? 0, clusterCount: model.constellation.topicCounts[id] ?? 0, isNeed: model.graphNeedIDs.contains(id))
                        .position(tooltipPosition(p, in: proxy.size))
                        .allowsHitTesting(false)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
                VStack(alignment: .trailing, spacing: 6) {
                    LookPicker(compact: proxy.size.width < 680)
                    if let hint = model.lookHint, proxy.size.width >= 600 {
                        Text(hint).font(Theme.fact).foregroundStyle(.secondary)
                            .padding(.horizontal, 12).frame(height: 28).background(Theme.wall.opacity(0.84), in: Capsule()).glassEffect(.regular, in: Capsule())
                    }
                }
                .padding(14)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topTrailing)
                HStack(alignment: .bottom) {
                    if proxy.size.width >= 620 { Legend() }
                    Spacer(minLength: 12)
                    ZoomControl(compact: proxy.size.width < 620, canShowMinimap: false)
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
                model.canvasSize = size
                // The side panel takes its room after the first fit, so fit again unless the owner has moved the view.
                if !model.graphMoved { model.fitGraph() }
            }
        }
        .focusable().focused($focused).focusEffectDisabled()
        .onAppear { focused = true; model.fitGraph() }
        .onKeyPress(.escape) {
            if model.graphLinkBox != nil { model.graphLinkBox = nil; return .handled }
            model.stepBack(); model.graphHover = nil; return .handled
        }
    }

    /// The line being dragged, or the one waiting for its words.
    private func joinPreview(in size: CGSize) -> some View {
        let from = rubber?.from ?? model.graphLinkBox?.from
        let target = rubber?.target ?? model.graphLinkBox?.to
        return Canvas { context, _ in
            guard let from, let a = model.graphScreen(from) else { return }
            let end = target.flatMap { model.graphScreen($0) } ?? rubber?.point ?? a
            var path = Path(); path.move(to: a); path.addLine(to: end)
            context.stroke(path, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [7, 5]))
            for p in [a, target != nil ? end : nil].compactMap({ $0 }) {
                context.stroke(Path(ellipseIn: CGRect(x: p.x - 16, y: p.y - 16, width: 32, height: 32)), with: .color(Theme.accent), lineWidth: 2.5)
            }
        }
        .frame(width: size.width, height: size.height).allowsHitTesting(false)
    }

    private func tooltipPosition(_ screen: CGPoint, in size: CGSize) -> CGPoint {
        let cardW = 248.0, cardH = 176.0
        let preferRight = screen.x + 26 + cardW < size.width - 16
        let x = preferRight ? screen.x + 26 + cardW / 2 : screen.x - 26 - cardW / 2
        let minX = min(cardW / 2 + 14, size.width / 2)
        let minY = min(cardH / 2 + 16, size.height / 2)
        let maxY = max(minY, size.height - cardH / 2 - 58)
        let y = min(max(screen.y - 12, minY), maxY)
        return CGPoint(x: min(max(x, minX), max(minX, size.width - minX)), y: y)
    }

    private func constellationBackdrop(size: CGSize) -> some View {
        let dark = colorScheme == .dark
        let centerColor = dark ? Color(red: 0.11, green: 0.115, blue: 0.13) : Color(red: 0.985, green: 0.98, blue: 0.965)
        let edgeColor = dark ? Color(red: 0.055, green: 0.057, blue: 0.068) : Color(red: 0.935, green: 0.93, blue: 0.91)
        return RadialGradient(
            colors: [centerColor, edgeColor],
            center: .center,
            startRadius: 20,
            endRadius: max(size.width, size.height) * 0.72
        )
        .frame(width: size.width, height: size.height)
    }

    // MARK: drawing

    private func draw(_ context: GraphicsContext, _ size: CGSize, pulse: Double) {
        let view = model.canvasView
        let layout = model.constellation
        let dark = colorScheme == .dark
        let focus = model.graphFocus
        let activeCluster = model.graphHoverCluster
        let matches = model.graphMatches
        let needIDs = model.graphNeedIDs
        let selected = model.selection
        let hovering = model.graphHover != nil
        let hubScreen = view.screen(CGPoint.zero)

        func alpha(_ id: String, _ kind: BoardGraph.NodeKind) -> Double {
            var a = 1.0
            if let focus, !focus.contains(id) { a = hovering ? 0.16 : 0.34 }
            if let matches, !matches.contains(id), kind != .round { a = min(a, 0.1) }
            return a
        }
        func point(_ id: String) -> CGPoint? { model.graphPoint(id).map(view.screen) }
        let visible = CGRect(origin: .zero, size: size).insetBy(dx: -80, dy: -80)

        // 1. Calm 1px concentric elliptical orbit rings centered on the game hub.
        let ringColor = dark ? Color.white.opacity(hovering ? 0.055 : 0.08) : Color.black.opacity(hovering ? 0.045 : 0.075)
        for radius in layout.orbits {
            let rx = radius * view.zoom
            let ry = radius * ConstellationLayout.orbitYScale * view.zoom
            guard rx > 12, ry > 12 else { continue }
            let rect = CGRect(x: hubScreen.x - rx, y: hubScreen.y - ry, width: rx * 2, height: ry * 2)
            context.stroke(Path(ellipseIn: rect), with: .color(ringColor), lineWidth: 1)
        }

        // 2. Central game hub ring (quiet glass/metallic focal anchor at (0,0)).
        let hubR: CGFloat = max(16.0, min(38.0, 26.0 * view.zoom))
        if visible.contains(hubScreen) {
            let outerR: CGFloat = hubR + 10
            let outer = CGRect(x: hubScreen.x - outerR, y: hubScreen.y - outerR, width: outerR * 2, height: outerR * 2)
            let hubInk = dark ? Color.white : Color.black
            context.stroke(Path(ellipseIn: outer), with: .color(hubInk.opacity(dark ? 0.08 : 0.07)), lineWidth: 1)
            let ring = CGRect(x: hubScreen.x - hubR, y: hubScreen.y - hubR, width: hubR * 2, height: hubR * 2)
            context.fill(Path(ellipseIn: ring), with: .color(hubInk.opacity(dark ? 0.06 : 0.03)))
            context.stroke(Path(ellipseIn: ring), with: .color(hubInk.opacity(dark ? 0.34 : 0.28)), lineWidth: 1.8)
            let innerR: CGFloat = hubR * 0.62
            let inner = CGRect(x: hubScreen.x - innerR, y: hubScreen.y - innerR, width: innerR * 2, height: innerR * 2)
            context.stroke(Path(ellipseIn: inner), with: .color(hubInk.opacity(dark ? 0.18 : 0.16)), lineWidth: 1)
            let mark = String(model.game.prefix(1)).uppercased()
            if !mark.isEmpty {
                context.draw(
                    Text(mark).font(.system(size: max(10, hubR * 0.56), weight: .semibold, design: .rounded))
                        .foregroundColor(hubInk.opacity(dark ? 0.85 : 0.72)),
                    at: hubScreen, anchor: .center
                )
            }
        }

        // 3. Radial starburst spokes inside every topic cluster.
        for spoke in layout.spokes {
            guard let a = point(spoke.from), let b = point(spoke.to), visible.contains(a) || visible.contains(b) else { continue }
            var path = Path(); path.move(to: a); path.addLine(to: b)
            let isLit = activeCluster == spoke.clusterID
            if isLit {
                context.stroke(path, with: .color(Theme.accent.opacity(spoke.primary ? 0.72 : 0.42)), lineWidth: spoke.primary ? 1.25 : 0.85)
            } else {
                let quietAlpha = hovering ? 0.03 : (spoke.primary ? (dark ? 0.13 : 0.11) : (dark ? 0.07 : 0.06))
                let color = dark ? Color.white.opacity(quietAlpha) : Color.black.opacity(quietAlpha)
                context.stroke(path, with: .color(color), lineWidth: spoke.primary ? 0.85 : 0.6)
            }
        }

        // 4. Explicit cross-links (replaces / user-drawn lines).
        for e in model.graph.edges where e.kind == .replaces || e.kind == .drawn {
            guard let a = point(e.from), let b = point(e.to), visible.contains(a) || visible.contains(b) else { continue }
            let lit = focus.map { $0.contains(e.from) && $0.contains(e.to) } ?? true
            var path = Path(); path.move(to: a); path.addLine(to: b)
            let faded = lit ? 1.0 : (hovering ? 0.12 : 0.45)
            context.stroke(path, with: .color(Theme.accent.opacity(0.9 * faded)), style: StrokeStyle(lineWidth: 1.8, dash: [6, 4]))
            drawJoin(context, from: a, to: b, label: e.label, faded: faded)
        }

        // 5. Satellite & hub nodes (small quiet dots first, bright ringed hubs on top).
        for n in model.graph.nodes.sorted(by: { $0.kind > $1.kind }) {
            guard let p = point(n.id), visible.contains(p) else { continue }
            let r = GraphStyle.radius(n, zoom: view.zoom, size: model.graphRoundSize[n.id] ?? 0)
            let a = alpha(n.id, n.kind)
            let isSelected = n.id == selected
            let isHovered = n.id == model.graphHover
            let inActiveCluster = activeCluster != nil && layout.clusterOf[n.id] == activeCluster
            let isNeed = needIDs.contains(n.id)
            let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)

            if isNeed {
                let haloR = r + 4 + pulse * 6
                let haloRect = CGRect(x: p.x - haloR, y: p.y - haloR, width: haloR * 2, height: haloR * 2)
                context.stroke(Path(ellipseIn: haloRect), with: .color(Color.orange.opacity((0.28 + pulse * 0.42) * a)), lineWidth: 1.4)
            }

            switch n.kind {
            case .picture:
                if inActiveCluster {
                    let color = n.status == .superseded ? Color.secondary.opacity(0.45) : Theme.accent
                    context.fill(Path(ellipseIn: rect), with: .color(color.opacity(a * (n.status == .candidate ? 0.78 : 1))))
                } else {
                    let baseColor: Color = dark ? Color.white : Color(red: 0.16, green: 0.17, blue: 0.2)
                    let op: Double = switch n.status {
                    case .locked: 0.92
                    case .chosen: 0.76
                    case .superseded: 0.22
                    default: dark ? 0.34 : 0.28
                    }
                    context.fill(Path(ellipseIn: rect), with: .color(baseColor.opacity(op * a)))
                }
                if n.status == .locked {
                    let ring = rect.insetBy(dx: -1.8, dy: -1.8)
                    context.stroke(Path(ellipseIn: ring), with: .color((inActiveCluster ? Theme.accent : (dark ? Color.white : Color.black)).opacity(0.85 * a)), lineWidth: 1.1)
                }
            case .round:
                let stroke = inActiveCluster ? Theme.accent : (dark ? Color.white : Color.black)
                context.fill(Path(ellipseIn: rect), with: .color(Theme.wall.opacity(a)))
                context.stroke(Path(ellipseIn: rect), with: .color(stroke.opacity((inActiveCluster ? 0.85 : 0.45) * a)), lineWidth: 1.1)
            case .decision:
                let fill = inActiveCluster || n.status == .locked ? Theme.accent : (dark ? Color.white.opacity(0.78) : Color(red: 0.18, green: 0.19, blue: 0.22).opacity(0.8))
                context.fill(Path(ellipseIn: rect), with: .color(fill.opacity(a)))
                if n.status == .locked {
                    let ring = rect.insetBy(dx: -2.4, dy: -2.4)
                    context.stroke(Path(ellipseIn: ring), with: .color((inActiveCluster ? Theme.accent : (dark ? Color.white : Color.black)).opacity(0.92 * a)), lineWidth: 1.4)
                }
            case .topic:
                let corner = max(5, r * 0.36)
                let shape = Path(roundedRect: rect, cornerRadius: corner)
                if inActiveCluster {
                    let glow = rect.insetBy(dx: -5, dy: -5)
                    context.stroke(Path(roundedRect: glow, cornerRadius: corner + 3), with: .color(Theme.accent.opacity(0.45 * a)), lineWidth: 2)
                }
                let bg = dark ? Color(red: 0.13, green: 0.135, blue: 0.155) : Color.white
                context.fill(shape, with: .color(bg.opacity(0.95 * a)))
                context.stroke(shape, with: .color((inActiveCluster ? Theme.accent : (dark ? Color.white.opacity(0.28) : Color.black.opacity(0.22))).opacity(a)), lineWidth: inActiveCluster ? 1.8 : 1.1)
                let symbol = topicSymbol(for: n.title)
                let icon = context.resolve(Text(Image(systemName: symbol)).font(.system(size: max(9, r * 0.72), weight: .semibold)).foregroundColor(inActiveCluster ? Theme.accentText : (dark ? .white.opacity(0.88) : .black.opacity(0.78))))
                context.draw(icon, at: p, anchor: .center)
            case .note:
                context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(.yellow.opacity(a)))
            }
            if isSelected || isHovered {
                let ring = rect.insetBy(dx: -4, dy: -4)
                context.stroke(Path(ellipseIn: ring), with: .color((isHovered ? Theme.accent : Color.primary).opacity(0.95)), lineWidth: isSelected ? 2 : 1.5)
            }
        }

        // 6. Zero label soup at rest: show labels only for hovered/active cluster hubs, selected node, or very deep zoom.
        for n in model.graph.nodes {
            guard let p = point(n.id), visible.contains(p) else { continue }
            let a = alpha(n.id, n.kind)
            let r = GraphStyle.radius(n, zoom: view.zoom, size: model.graphRoundSize[n.id] ?? 0)
            let isSelected = n.id == selected
            let isHovered = n.id == model.graphHover
            let isActiveTopic = n.kind == .topic && activeCluster == n.id
            var label: String?, anchor = UnitPoint.leading, at = CGPoint(x: p.x + r + 5, y: p.y), bold = false
            switch n.kind {
            case .topic where isActiveTopic || isHovered || isSelected || view.zoom > 1.35:
                label = n.title; anchor = .bottom; at = CGPoint(x: p.x, y: p.y - r - 6); bold = true
            case .decision where isSelected || isHovered || view.zoom > 1.65:
                label = String(n.title.prefix(34))
            case .round where isSelected || isHovered || view.zoom > 1.85:
                label = "R\(Int(n.id.drop { !$0.isNumber }) ?? 0) · \(model.graphRoundSize[n.id] ?? 0)"; anchor = .bottom; at = CGPoint(x: p.x, y: p.y - r - 4)
            case .picture where isSelected || isHovered || view.zoom > 2.2:
                label = String(n.title.prefix(28))
            default: break
            }
            guard let label else { continue }
            var text = Text(label).font(.system(size: bold ? 12 : 10.5, weight: bold ? .semibold : .medium))
            text = text.foregroundColor(n.kind == .topic && isActiveTopic ? Theme.accentText : (dark ? .white.opacity(0.92) : .black.opacity(0.86)))
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: dark ? .black.opacity(0.85) : Theme.wall, radius: 3, x: 0, y: 0, blendMode: .normal, options: []))
                layer.opacity = a
                layer.draw(text, at: at, anchor: anchor)
            }
        }
    }

    private func topicSymbol(for title: String) -> String {
        let lower = title.lowercased()
        if lower.contains("tool") || lower.contains("gear") || lower.contains("equip") { return "wrench.and.screwdriver" }
        if lower.contains("light") || lower.contains("mood") || lower.contains("time") { return "sun.max" }
        if lower.contains("ui") || lower.contains("hud") || lower.contains("menu") { return "macwindow" }
        if lower.contains("sound") || lower.contains("audio") || lower.contains("music") { return "waveform" }
        if lower.contains("look") || lower.contains("art") || lower.contains("style") || lower.contains("visual") { return "paintpalette" }
        if lower.contains("world") || lower.contains("city") || lower.contains("env") || lower.contains("level") { return "building.2" }
        if lower.contains("player") || lower.contains("char") || lower.contains("hand") || lower.contains("arm") { return "figure.stand" }
        if lower.contains("feel") || lower.contains("core") || lower.contains("play") || lower.contains("loop") { return "sparkles" }
        if lower.contains("cam") || lower.contains("view") || lower.contains("shot") { return "camera" }
        if lower.contains("platform") || lower.contains("rig") || lower.contains("rope") { return "square.stack.3d.up" }
        if lower.contains("color") || lower.contains("palette") { return "swatchpalette" }
        return "circle.hexagongrid"
    }
}

/// The arrowhead in the middle of a line someone drew, pointing the way it was drawn, and its words.
private func drawJoin(_ context: GraphicsContext, from a: CGPoint, to b: CGPoint, label: String, faded: Double) {
    let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), angle = atan2(b.y - a.y, b.x - a.x), r = 7.0
    var arrow = Path()
    arrow.move(to: CGPoint(x: mid.x + cos(angle) * r, y: mid.y + sin(angle) * r))
    arrow.addLine(to: CGPoint(x: mid.x + cos(angle + 2.5) * r, y: mid.y + sin(angle + 2.5) * r))
    arrow.addLine(to: CGPoint(x: mid.x + cos(angle - 2.5) * r, y: mid.y + sin(angle - 2.5) * r))
    arrow.closeSubpath()
    context.fill(arrow, with: .color(Theme.accent.opacity(faded)))
    guard !label.isEmpty else { return }
    context.drawLayer { layer in
        layer.addFilter(.shadow(color: Theme.wall, radius: 2.5, x: 0, y: 0, blendMode: .normal, options: []))
        layer.opacity = faded
        layer.draw(Text(label).font(.system(size: 11.5, weight: .semibold)).foregroundColor(Theme.accentText), at: CGPoint(x: mid.x, y: mid.y - 12))
    }
}

/// Where a line gets its words: type your own or pick a common one. Words are optional.
private struct GraphLinkForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    @FocusState private var typing: Bool
    let box: GraphLinkBox
    static let common = ["then", "replaces", "same light", "better than"]
    private func name(_ id: String) -> String { String((model.graph.node(id)?.title ?? id).replacingOccurrences(of: "\n", with: " ").prefix(26)) }

    var body: some View {
        let label = Binding(get: { model.graphLinkBox?.label ?? "" }, set: { model.graphLinkBox?.label = $0 })
        VStack(alignment: .leading, spacing: 2) {
            Text("\(name(box.from)) → \(name(box.to))").font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
                .padding(.horizontal, 9).padding(.bottom, 4)
            TextField("Words on the line (optional)", text: label)
                .textFieldStyle(.plain).font(.system(size: 13))
                .padding(.horizontal, 9).padding(.vertical, 7)
                .overlay { RoundedRectangle(cornerRadius: 7).stroke(Theme.accent, lineWidth: 1.5) }
                .focused($typing)
                .onSubmit { model.saveGraphLink(label: model.graphLinkBox?.label ?? "", undo: undo) }
                .onExitCommand { model.graphLinkBox = nil }
                .padding(.bottom, 4)
            ForEach(Self.common, id: \.self) { words in
                Button { model.saveGraphLink(label: words, undo: undo) } label: { Text(words).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }
                    .buttonStyle(.plain).font(.system(size: 13)).padding(.horizontal, 9).padding(.vertical, 4)
            }
            Divider().padding(.vertical, 3)
            Button { model.saveGraphLink(label: "", undo: undo) } label: { Text("No label").frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }
                .buttonStyle(.plain).font(.system(size: 13)).padding(.horizontal, 9).padding(.vertical, 4)
            Button { model.graphLinkBox = nil } label: { Text("Cancel").frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }
                .buttonStyle(.plain).font(.system(size: 13)).foregroundStyle(.secondary).padding(.horizontal, 9).padding(.vertical, 4)
        }
        .padding(7).frame(width: 236)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.primary.opacity(0.12), lineWidth: 1))
        .shadow(color: .black.opacity(0.28), radius: 16, y: 6)
        .onAppear { typing = true }
    }
}

/// The one small control: lets the owner pick the look by hand. Auto follows what is selected or filtered.
private struct LookPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    var compact = false

    var body: some View {
        let dark = colorScheme == .dark
        let activeInk = dark ? Color.white : Color.black
        let idleInk = dark ? Color.white.opacity(0.68) : Color.black.opacity(0.62)
        if compact {
            Menu {
                ForEach(GraphLook.allCases, id: \.self) { look in
                    Button { model.graphLook = look } label: {
                        if model.graphLook == look { Label(look.rawValue, systemImage: "checkmark") } else { Text(look.rawValue) }
                    }
                }
            } label: {
                Label(model.graphLook.rawValue, systemImage: "circle.hexagongrid")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(activeInk)
                    .padding(.horizontal, 12).frame(height: 32)
            }
            .menuStyle(.borderlessButton).fixedSize()
            .background(Theme.wall.opacity(0.84), in: Capsule())
            .glassEffect(.regular, in: Capsule())
        } else {
            HStack(spacing: 2) {
                ForEach(GraphLook.allCases, id: \.self) { look in
                    let active = model.graphLook == look
                    Button { model.graphLook = look } label: {
                        Text(look.rawValue).font(.system(size: 12, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? activeInk : idleInk)
                            .padding(.horizontal, 11).frame(height: 26)
                            .background(Capsule().fill(active ? Theme.pillActive : .clear))
                    }
                    .buttonStyle(.plain)
                    .help(help(look))
                }
            }
            .padding(3).background(Theme.wall.opacity(0.84), in: Capsule()).glassEffect(.regular, in: Capsule())
        }
    }

    private func help(_ look: GraphLook) -> String {
        switch look {
        case .auto: "Follows what you select or filter: whole board, around a thing, or an outline of a topic"
        case .overview: "Always the whole board"
        case .around: "The selected thing in the middle with what it touches"
        case .outline: "Topic, decisions and pictures in tidy rows"
        }
    }
}

/// Around it: the middle thing, what it touches in a ring, and what those touch in an outer ring. Pictures show as pictures.
private struct AroundScene: View {
    @Environment(AppModel.self) private var model
    let look: WebLook
    let view: CanvasView

    var body: some View {
        let byID = Dictionary(look.spots.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                for e in look.edges {
                    guard let a = byID[e.from], let b = byID[e.to] else { continue }
                    var path = Path()
                    let pa = view.screen(CGPoint(x: a.x, y: a.y)), pb = view.screen(CGPoint(x: b.x, y: b.y))
                    path.move(to: pa)
                    if look.outline {
                        let mid = (pa.x + pb.x) / 2
                        path.addCurve(to: pb, control1: CGPoint(x: mid, y: pa.y), control2: CGPoint(x: mid, y: pb.y))
                    } else { path.addLine(to: pb) }
                    let ring2 = a.ring == 2 || b.ring == 2
                    switch e.kind {
                    case .decided: context.stroke(path, with: .color(Theme.accent.opacity(0.85)), lineWidth: 1.6)
                    case .topic: context.stroke(path, with: .color(Theme.accent.opacity(0.4)), lineWidth: 1)
                    case .nextRound: context.stroke(path, with: .color(.primary.opacity(0.3)), lineWidth: 1)
                    case .madeIn: context.stroke(path, with: .color(.secondary.opacity(ring2 ? 0.28 : 0.45)), lineWidth: ring2 ? 0.8 : 1.1)
                    case .replaces, .drawn:
                        context.stroke(path, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        drawJoin(context, from: pa, to: pb, label: e.label, faded: 1)
                    }
                }
            }
            ForEach(look.captions.indices, id: \.self) { i in
                let c = look.captions[i], p = view.screen(CGPoint(x: c.x, y: c.y))
                Text(c.text).font(Theme.fact).foregroundStyle(.secondary).frame(width: 520, alignment: .leading).position(x: p.x + 260, y: p.y)
            }
            ForEach(look.spots, id: \.id) { spot in
                if let node = model.graph.node(spot.id) {
                    AroundNode(node: node, spot: spot, zoom: view.zoom, hovering: model.graphHover == spot.id, outline: look.outline)
                        .position(view.screen(CGPoint(x: spot.x, y: spot.y)))
                        .transition(.scale(scale: 0.2).combined(with: .opacity))
                }
            }
            if look.hidden > 0 {
                Text("+ \(look.hidden) more pictures not shown")
                    .font(Theme.fact).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).position(x: model.canvasSize.width / 2, y: model.canvasSize.height - 84)
            }
        }
        .animation(.smooth(duration: 0.4), value: look.id)
    }
}

private struct AroundNode: View {
    @Environment(AppModel.self) private var model
    let node: BoardGraph.Node
    let spot: AroundLayout.Spot
    let zoom: Double
    let hovering: Bool
    var outline = false

    var body: some View {
        let w = spot.width * zoom, h = spot.size * zoom, ts = max(0.55, min(zoom, 1.5))
        Group {
            switch node.kind {
            case .picture: picture(side: h)
            case .round:
                Text("R\(Int(node.id.drop { !$0.isNumber }) ?? 0)")
                    .font(.system(size: max(7.5, 10.5 * ts), weight: .semibold).monospacedDigit())
                    .minimumScaleFactor(0.55)
                    .lineLimit(1)
                    .foregroundStyle(.primary)
                    .frame(width: h, height: h)
                    .background(Circle().fill(Theme.wall)).overlay(Circle().strokeBorder(.primary.opacity(0.7), lineWidth: 1.2))
            case .decision:
                Text(node.title.replacingOccurrences(of: "\n", with: " ")).font(.system(size: (spot.ring == 0 ? 14 : outline ? 13 : 11.5) * ts, weight: node.status == .locked ? .bold : .medium))
                    .foregroundStyle(Theme.accentText).lineLimit(1).truncationMode(.tail).padding(.horizontal, 10 * ts)
                    .frame(width: w, height: max(h, 26 * ts))
                    .background(Capsule().fill(Theme.accent.opacity(0.22))).background(Capsule().fill(Theme.wall))
                    .overlay(Capsule().strokeBorder(Theme.accent, lineWidth: node.status == .locked ? 2 : 1))
            case .topic:
                Text(node.title).font(.system(size: 13 * ts, weight: .bold)).foregroundStyle(.primary).lineLimit(1).padding(.horizontal, 10 * ts)
                    .frame(width: w, height: max(h, 28 * ts))
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.accent.opacity(0.28))).background(RoundedRectangle(cornerRadius: 8).fill(Theme.wall))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.accent, lineWidth: 1.4))
            case .note:
                RoundedRectangle(cornerRadius: 3).fill(.yellow).frame(width: h, height: h)
            }
        }
        .scaleEffect(hovering ? 1.08 : 1)
        .animation(.smooth(duration: 0.15), value: hovering)
    }

    private func picture(side: Double) -> some View {
        let url = model.library.all[node.id].flatMap { model.library.pictures(of: $0).first }.flatMap { model.workspace?.thumbnailURL(of: $0) }
        let shape = RoundedRectangle(cornerRadius: spot.ring == 0 ? 12 : 8)
        let locked = node.status == .locked
        return ZStack(alignment: .bottom) {
            FilePicture(url: url, side: spot.ring == 0 ? 640 : 320).frame(width: side, height: side).clipShape(shape)
                .opacity(node.status == .superseded ? 0.5 : 1)
                .overlay(shape.strokeBorder(locked ? Theme.accent : node.status == .chosen ? Color.primary.opacity(0.8) : Color.primary.opacity(0.12), lineWidth: locked ? 2.5 : node.status == .chosen ? 1.5 : 0.8))
                .overlay { if spot.ring == 0 { shape.strokeBorder(.white, lineWidth: 2).padding(-4) } }
                .shadow(color: .black.opacity(spot.ring == 0 ? 0.5 : 0.25), radius: spot.ring == 0 ? 14 : 4, y: 3)
            if spot.ring == 0 {
                Text(node.title.replacingOccurrences(of: "\n", with: " ")).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    .padding(.horizontal, 8).padding(.vertical, 3).background(.black.opacity(0.55), in: Capsule()).foregroundStyle(.white)
                    .offset(y: 26).fixedSize()
            }
        }
    }
}

private struct Tooltip: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    let node: BoardGraph.Node
    let size: Int
    var clusterCount = 0
    var isNeed = false

    private var thumbnailURL: URL? {
        guard node.kind == .picture, let record = model.library.all[node.id] else { return nil }
        return model.library.pictures(of: record).first.flatMap { model.workspace?.thumbnailURL(of: $0) }
    }

    private var mediaKindLabel: String {
        guard let record = model.library.all[node.id], let ext = model.files(of: record).first?.url.pathExtension.lowercased() else {
            return node.kind.rawValue.capitalized
        }
        switch ext {
        case "mp4", "mov", "webm": return "Video"
        case "glb", "gltf", "usdz", "obj", "fbx": return "3D Model"
        default: return "Picture"
        }
    }

    var body: some View {
        let dark = colorScheme == .dark
        VStack(alignment: .leading, spacing: 8) {
            if let url = thumbnailURL {
                FilePicture(url: url, side: 320)
                    .frame(width: 224, height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75))
            }
            HStack(spacing: 6) {
                Circle()
                    .fill(isNeed ? Color.orange : (node.status == .locked ? Theme.accent : Color.secondary.opacity(0.6)))
                    .frame(width: 6, height: 6)
                Text(node.topic ?? node.kind.rawValue.capitalized)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isNeed ? Color.orange : Theme.accentText)
                Spacer(minLength: 4)
                Text(kindBadge)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(dark ? Color.white.opacity(0.68) : Color.secondary)
            }
            Text(node.title.replacingOccurrences(of: "\n", with: " "))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(dark ? Color.white : Color.primary)
                .lineLimit(2)
            Divider().opacity(0.45)
            VStack(spacing: 4) {
                if let statusLabel {
                    row("Status", statusLabel)
                }
                if let round = node.round {
                    row("Round", "R\(Int(round.drop { !$0.isNumber }) ?? 0)")
                }
                if node.kind == .round {
                    row("Items", "\(size)")
                } else if node.kind == .topic {
                    row("Nodes", "\(clusterCount)")
                } else if node.kind == .picture {
                    row("Media", mediaKindLabel)
                }
            }
        }
        .padding(11)
        .frame(width: 246, alignment: .leading)
        .background((dark ? Color(red: 0.11, green: 0.115, blue: 0.13) : Color.white).opacity(dark ? 0.88 : 0.92), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(dark ? 0.14 : 0.1), lineWidth: 0.9))
        .shadow(color: .black.opacity(dark ? 0.42 : 0.14), radius: 16, y: 6)
    }

    private func row(_ key: String, _ value: String) -> some View {
        let dark = colorScheme == .dark
        return HStack {
            Text(key).font(.system(size: 11)).foregroundStyle(dark ? Color.white.opacity(0.65) : Color.secondary)
            Spacer()
            Text(value).font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(dark ? Color.white : Color.primary)
        }
    }

    private var kindBadge: String {
        switch node.kind {
        case .picture: mediaKindLabel
        case .round: "Round"
        case .decision: "Decision"
        case .topic: "Cluster"
        case .note: "Note"
        }
    }

    private var statusLabel: String? {
        if isNeed { return "Needs You" }
        return node.status?.rawValue.capitalized
    }
}

/// The back button's words, or just its arrow when the window is narrow and the look picker needs the room.
private struct BackLabel: LabelStyle {
    var iconOnly: Bool
    func makeBody(configuration: Configuration) -> some View {
        if iconOnly { configuration.icon } else { HStack(spacing: 6) { configuration.icon; configuration.title } }
    }
}

private struct Legend: View {
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        let dark = colorScheme == .dark
        let ink = dark ? Color.white.opacity(0.75) : Color.secondary
        let needColor = Color(red: 0.96, green: 0.55, blue: 0.05)
        HStack(spacing: 13) {
            item(Circle().strokeBorder(Theme.accent, lineWidth: 1.4).frame(width: 8, height: 8), "locked")
            item(Circle().strokeBorder(needColor, lineWidth: 1.2).frame(width: 8, height: 8), "needs you")
            item(Circle().fill(ink.opacity(0.75)).frame(width: 5.5, height: 5.5), "candidate")
            item(RoundedRectangle(cornerRadius: 3).strokeBorder(ink.opacity(0.6), lineWidth: 1).frame(width: 9, height: 9), "topic")
        }
        .font(.system(size: 11)).foregroundStyle(ink).lineLimit(1).fixedSize()
        .padding(.horizontal, 13).frame(height: 30)
        .background((dark ? Color(red: 0.11, green: 0.115, blue: 0.13) : Color.white).opacity(0.86), in: Capsule())
        .glassEffect(.regular, in: Capsule())
    }
    private func item<V: View>(_ shape: V, _ name: String) -> some View { HStack(spacing: 5) { shape; Text(name) } }
}
