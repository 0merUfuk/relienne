import BoardCore
import SwiftUI

/// The whole board as a web: a dot for every picture, round, decision and topic, and a line wherever two of them touch.
struct GraphScreen: View {
    @Environment(AppModel.self) private var model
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
                Canvas { context, size in draw(context, size) }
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
                    }
                    .buttonStyle(.plain).padding(.horizontal, proxy.size.width < 700 ? 10 : 14).frame(height: 32)
                    .glassEffect(.regular.interactive(), in: Capsule())
                    .padding(14)
                    .help("Back to the whole board (Esc)")
                }
                if rubber != nil || model.graphLinkBox != nil { joinPreview(in: proxy.size) }
                if let box = model.graphLinkBox, let a = model.graphScreen(box.from), let b = model.graphScreen(box.to) {
                    // Beside the dot you dropped on, so the two pictures stay in sight.
                    let right = b.x + 80 + 236 < proxy.size.width || b.x < proxy.size.width / 2
                    GraphLinkForm(box: box)
                        .position(x: min(max(right ? b.x + 80 + 118 : b.x - 80 - 118, 130), proxy.size.width - 130), y: min(max(b.y, 130), proxy.size.height - 150))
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
                    Tooltip(node: node, size: model.graphRoundSize[id] ?? 0)
                        .position(tooltipPosition(p, in: proxy.size))
                        .allowsHitTesting(false)
                }
                VStack(alignment: .trailing, spacing: 6) {
                    LookPicker()
                    if let hint = model.lookHint {
                        Text(hint).font(Theme.fact).foregroundStyle(.secondary)
                            .padding(.horizontal, 12).frame(height: 28).glassEffect(.regular, in: Capsule())
                    }
                }
                .padding(14)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topTrailing)
                HStack(alignment: .bottom) {
                    if proxy.size.width > 560 { Legend() }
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
                drawJoin(context, from: a, to: b, label: e.label, faded: faded)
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
        .shadow(color: .black.opacity(0.28), radius: 16, y: 6)
        .onAppear { typing = true }
    }
}

/// The one small control: lets the owner pick the look by hand. Auto follows what is selected or filtered.
private struct LookPicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 2) {
            ForEach(GraphLook.allCases, id: \.self) { look in
                Button { model.graphLook = look } label: {
                    Text(look.rawValue).font(.system(size: 12, weight: model.graphLook == look ? .semibold : .regular))
                        .foregroundStyle(model.graphLook == look ? Color.primary : Color.secondary)
                        .padding(.horizontal, 11).frame(height: 26)
                        .background(Capsule().fill(model.graphLook == look ? Color.primary.opacity(0.16) : .clear))
                }
                .buttonStyle(.plain)
                .help(help(look))
            }
        }
        .padding(3).glassEffect(.regular, in: Capsule())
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
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.primary)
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

/// The back button's words, or just its arrow when the window is narrow and the look picker needs the room.
private struct BackLabel: LabelStyle {
    var iconOnly: Bool
    func makeBody(configuration: Configuration) -> some View {
        if iconOnly { configuration.icon } else { HStack(spacing: 6) { configuration.icon; configuration.title } }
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
        .font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1).fixedSize()
        .padding(.horizontal, 14).frame(height: 32)
        .glassEffect(.regular, in: Capsule())
    }
    private func item<V: View>(_ shape: V, _ name: String) -> some View { HStack(spacing: 5) { shape; Text(name) } }
}
