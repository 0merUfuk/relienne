import AppKit
import BoardCore
import SwiftUI

// MARK: frames

/// Named boxes behind the cards. Only the name and the corner grip take the pointer,
/// so you can still pan and double-click inside a frame.
struct FrameLayer: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    @Binding var drag: CanvasDrag?
    let focus: () -> Void

    var body: some View {
        let view = model.canvasView
        ForEach(model.frames.sorted { $0.key < $1.key }, id: \.key) { id, saved in
            let frame = live(id, saved)
            let origin = view.screen(frame.rect.origin)
            let selected = model.selectedFrame == id
            ZStack(alignment: .topLeading) {
                if !frame.isCluster || selected {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(frame.isCluster ? Color.clear : Color.primary.opacity(0.015))
                        .strokeBorder(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.primary.opacity(frame.isCluster ? 0.12 : 0.14)),
                                      style: StrokeStyle(lineWidth: selected ? 2 : 1.5, dash: frame.isCluster ? [6, 5] : []))
                        .allowsHitTesting(false)
                }
                VStack(alignment: .leading, spacing: 6) {
                    title(id, frame)
                    if frame.isCluster && !frame.palette.isEmpty {
                        PaletteStrip(hexes: frame.palette)
                            .padding(.horizontal, 14)
                    }
                }
                grip(id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            .frame(width: frame.width, height: frame.height, alignment: .topLeading)
            .scaleEffect(view.zoom, anchor: .topLeading)
            .offset(x: origin.x, y: origin.y)
        }
    }

    private func live(_ id: String, _ saved: FrameState) -> FrameState {
        var f = saved
        switch drag {
        case .frame(let moving, _, let by) where moving == id: f.x += by.width; f.y += by.height
        case .resize(let sizing, let by) where sizing == id: f = model.resized(saved, by: by)
        default: break
        }
        return f
    }

    @ViewBuilder private func title(_ id: String, _ frame: FrameState) -> some View {
        if model.renamingFrame == id {
            FrameNameBox(id: id, name: frame.title)
        } else {
            Text(frame.title)
                .font(.system(size: frame.isCluster ? 25 : 15, weight: .bold))
                .foregroundStyle(frame.isCluster ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                .lineLimit(1)
                .padding(.horizontal, 14).padding(.top, frame.isCluster ? 2 : 10).padding(.bottom, frame.isCluster ? 0 : 10)
                .frame(maxWidth: frame.width - 20, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                .contentShape(Rectangle())
                .onTapGesture {
                    model.saveNote(undo: undo); model.linkBox = nil
                    model.selectFrame(id); focus()
                    if NSApp.currentEvent?.clickCount == 2 { model.renamingFrame = id }
                }
                .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named(canvasSpace))
                    .onChanged { value in
                        // Which cards come along is settled when the drag starts.
                        let held: [String]
                        if case .frame(_, let already, _) = drag { held = already }
                        else { held = model.frames[id].map(model.cards(in:)) ?? []; model.selectFrame(id); focus() }
                        drag = .frame(id, held: held, by: canvasDistance(value.translation))
                    }
                    .onEnded { _ in
                        if case .frame(let id, let held, let by) = drag { model.moveFrame(id, with: held, by: by, undo: undo) }
                        drag = nil
                    })
                .contextMenu {
                    Button("Rename Frame") { model.selectFrame(id); model.renamingFrame = id }
                    Button("Zoom to Frame") { model.zoomToFrame(id) }
                    Button(frame.isCluster ? "Show Box Outline" : "Make Floating Cluster") {
                        model.setFrameStyle(id, style: frame.isCluster ? nil : "cluster", undo: undo)
                    }
                    if let f = model.frames[id], model.cards(in: f).count > 1 {
                        Divider()
                        Button("Pack Frame as Hero Bento") { model.packHeroBento(model.cards(in: f), inside: id, undo: undo) }
                        Button("Pack Frame Seamless (PureRef)") { model.packSeamless(model.cards(in: f), inside: id, undo: undo) }
                        Button("Pack Frame in Columns") { model.packMasonry(model.cards(in: f), inside: id, undo: undo) }
                        Button("Pack Frame Tightly") { model.packShelves(model.cards(in: f), inside: id, undo: undo) }
                        Button("Extract Color Palette") { model.extractPalette(forFrame: id, undo: undo) }
                    }
                    Divider()
                    Button("Remove Frame (Cards Stay)") { model.selectFrame(id); model.removeSelected(undo: undo) }
                }
                .help("Drag to move the frame with its cards. Double-click to rename.")
        }
    }

    private func grip(_ id: String) -> some View {
        Image(systemName: "arrow.down.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
            .frame(width: 22, height: 22).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named(canvasSpace))
                .onChanged { value in drag = .resize(id, by: canvasDistance(value.translation)) }
                .onEnded { _ in
                    if case .resize(let id, let by) = drag { model.resizeFrame(id, by: by, undo: undo) }
                    drag = nil
                })
            .help("Drag to resize the frame")
            .accessibilityLabel("Resize frame")
    }

    private func canvasDistance(_ screen: CGSize) -> CGSize {
        CGSize(width: screen.width / model.canvasView.zoom, height: screen.height / model.canvasView.zoom)
    }
}

private struct FrameNameBox: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    let id: String
    @State var name: String
    @State private var was = ""
    @FocusState private var typing: Bool

    var body: some View {
        TextField("Frame name", text: $name)
            .textFieldStyle(.plain).font(.system(size: 15, weight: .bold)).frame(width: 180)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 7))
            .padding(4)
            .focused($typing)
            .onAppear { was = name; typing = true }
            .onSubmit { model.renameFrame(id, to: name, was: was, undo: undo) }
            .onExitCommand { model.renamingFrame = nil }
            .onChange(of: typing) { _, now in if !now && model.renamingFrame == id { model.renameFrame(id, to: name, was: was, undo: undo) } }
    }
}

// MARK: connections

private func path(_ route: LinkRoute) -> Path {
    var p = Path()
    p.move(to: route.start)
    p.addCurve(to: route.end, control1: route.control1, control2: route.control2)
    return p
}

extension AppModel {
    /// The lines to draw, given where the cards are on screen.
    func drawnLines(_ rects: [String: CGRect]) -> [(id: String, link: LinkState, route: LinkRoute)] {
        linksHere.compactMap { id, link in
            guard let a = rects[link.from], let b = rects[link.to] else { return nil }
            return (id, link, LinkRoute(from: a, to: b))
        }
    }
    /// A line is lit when it's selected, or when the one selected card is at one of its ends.
    func isLit(_ id: String, _ link: LinkState) -> Bool {
        let single = selectedCards.count == 1 ? selectedCards.first : nil
        return selectedLink == id || single == link.from || single == link.to
    }
}

/// The lines between cards. They run behind the cards; the line being drawn is dashed.
struct LinkLayer: View {
    @Environment(AppModel.self) private var model
    let rects: [String: CGRect]
    let drag: CanvasDrag?

    var body: some View {
        let lines = model.drawnLines(rects).map { (route: $0.route, on: model.isLit($0.id, $0.link)) }
        Canvas { context, _ in
            for line in lines {
                context.stroke(path(line.route), with: line.on ? .color(Theme.accent) : .color(.primary.opacity(0.3)), lineWidth: line.on ? 2 : 1.2)
            }
            let dashed = StrokeStyle(lineWidth: 2.5, dash: [6, 4])
            if case .connect(let from, let point) = drag, let a = rects[from] {
                context.stroke(path(LinkRoute(from: a, to: CGRect(origin: point, size: .zero))), with: .color(Theme.accent), style: dashed)
            }
            if let box = model.linkBox, box.id == nil, let a = rects[box.from], let b = rects[box.to] {
                context.stroke(path(LinkRoute(from: a, to: b)), with: .color(Theme.accent), style: dashed)
            }
        }
        .allowsHitTesting(false)
    }
}

/// The words on the lines. They sit above the cards, so a line passing behind a card still says what it is.
struct LinkLabels: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    let rects: [String: CGRect]

    var body: some View {
        ForEach(model.drawnLines(rects), id: \.id) { line in
            Group {
                if line.link.label.isEmpty {
                    Circle().fill(model.isLit(line.id, line.link) ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.secondary)).frame(width: 7, height: 7).padding(7)
                } else {
                    Text(line.link.label).font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                        .padding(.horizontal, 7).padding(.vertical, 3).background(Theme.wall, in: Capsule())
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { model.saveNote(undo: undo); model.editLink(line.id) }
            .help("Click to change or remove this connection")
            .accessibilityLabel("Connection \(line.link.label)")
            .accessibilityAddTraits(.isButton)
            .scaleEffect(min(max(model.canvasView.zoom, 0.7), 1.3))
            .position(line.route.middle)
        }
    }
}

/// The four dots you drag from to connect one card to another.
struct ConnectHandles: View {
    @Environment(AppModel.self) private var model
    let rects: [String: CGRect]
    @Binding var hovered: String?
    @Binding var drag: CanvasDrag?

    var body: some View {
        let single = model.selectedCards.count == 1 ? model.selectedCards.first : nil
        let dragging: String? = if case .connect(let from, _) = drag { from } else { nil }
        let zoomOK = model.canvasView.zoom >= 0.55
        let show = dragging ?? (model.isTyping || drag != nil ? nil : (hovered ?? (zoomOK ? single : nil)))
        if case .connect(let from, let point) = drag, let target = target(at: point, from: from), let r = rects[target] {
            RoundedRectangle(cornerRadius: 12).stroke(Theme.accent, lineWidth: 3).frame(width: r.width + 6, height: r.height + 6)
                .position(x: r.midX, y: r.midY).allowsHitTesting(false)
        }
        if let show, let r = rects[show], (dragging != nil || (r.width >= 60 && r.height >= 36)) {
            let spots = [CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.maxX, y: r.midY), CGPoint(x: r.midX, y: r.maxY), CGPoint(x: r.minX, y: r.midY)]
            ForEach(Array(spots.enumerated()), id: \.offset) { _, spot in
                Circle().fill(Theme.accent).overlay(Circle().stroke(.white, lineWidth: 1.2)).frame(width: 9, height: 9)
                    .padding(5).contentShape(Circle())
                    .onHover { if $0 { hovered = show } }
                    .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named(canvasSpace))
                        .onChanged { value in drag = .connect(show, to: value.location) }
                        .onEnded { value in
                            drag = nil
                            if let target = target(at: value.location, from: show) { model.connect(show, to: target) }
                        })
                    .help("Drag to another card to connect them")
                    .accessibilityLabel("Connect from this card")
                    .position(spot)
            }
        }
    }

    /// The topmost other card under the pointer.
    private func target(at point: CGPoint, from: String) -> String? {
        model.cardsInOrder.map(\.record.id).reversed().first { $0 != from && rects[$0]?.insetBy(dx: -6, dy: -6).contains(point) == true }
    }
}

/// Where a connection gets its words: type your own or pick a common one.
struct LinkBoxView: View {
    @Environment(AppModel.self) private var model
    let rects: [String: CGRect]
    let size: CGSize

    var body: some View {
        if let box = model.linkBox, let a = rects[box.from], let b = rects[box.to] {
            let middle = LinkRoute(from: a, to: b).middle
            LinkForm()
                .id(box.id ?? "\(box.from)>\(box.to)")
                .position(x: min(max(middle.x, 120), size.width - 120), y: min(max(middle.y + 100, 130), size.height - 150))
        }
    }
}

private struct LinkForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    @FocusState private var typing: Bool
    static let common = ["built from", "variant of", "replaces", "same style"]

    var body: some View {
        let label = Binding(get: { model.linkBox?.label ?? "" }, set: { model.linkBox?.label = $0 })
        VStack(alignment: .leading, spacing: 2) {
            TextField("Words on the line (optional)", text: label)
                .textFieldStyle(.plain).font(.system(size: 13))
                .padding(.horizontal, 9).padding(.vertical, 7)
                .overlay { RoundedRectangle(cornerRadius: 7).stroke(Theme.accent, lineWidth: 1.5) }
                .focused($typing)
                .onSubmit { model.saveLink(undo: undo) }
                .onExitCommand { model.linkBox = nil }
                .padding(.bottom, 4)
            ForEach(Self.common, id: \.self) { words in
                Button { model.saveLink(label: words, undo: undo) } label: { Text(words).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }
                    .buttonStyle(.plain).font(.system(size: 13)).padding(.horizontal, 9).padding(.vertical, 4)
            }
            if model.linkBox?.id != nil {
                Divider().padding(.vertical, 3)
                Button { model.removeLink(undo: undo) } label: { Text("Remove Connection").frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }
                    .buttonStyle(.plain).font(.system(size: 13)).foregroundStyle(.red).padding(.horizontal, 9).padding(.vertical, 4)
            }
        }
        .padding(7).frame(width: 216)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.primary.opacity(0.12), lineWidth: 1))
        .shadow(color: .black.opacity(0.28), radius: 16, y: 6)
        .onAppear { typing = true }
    }
}

// MARK: notes and groups

private struct PaletteStrip: View {
    let hexes: [String]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(hexes, id: \.self) { hex in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color(hexString: hex))
                        .frame(width: 24, height: 15)
                        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(.primary.opacity(0.16), lineWidth: 0.7))
                }
                .help(hex)
            }
        }
        .allowsHitTesting(false)
    }
}

private extension Color {
    init(hexString: String) {
        let cleaned = hexString.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }
}

private struct NoteFace<Content: View>: View {
    var selected: Bool
    var lifted = false
    var tint: NoteTint = .warm
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Note").font(.system(size: 10.5, weight: .medium)).foregroundStyle(.secondary)
            content()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.noteFill(tint), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(alignment: .leading) { accentBar.frame(width: 3).padding(.vertical, 11) }
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Theme.accent, lineWidth: 3).padding(-2)
            } else {
                RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.primary.opacity(0.12), lineWidth: 0.8)
            }
        }
        .shadow(color: .black.opacity(lifted ? 0.28 : 0.12), radius: lifted ? 18 : 6, y: lifted ? 10 : 3)
    }

    private var accentBar: Color {
        switch tint {
        case .warm: Theme.accent
        case .amber: .orange
        case .sage: .green
        case .slate: .teal
        case .coral: .pink
        }
    }
}

struct NoteCard: View {
    @Environment(AppModel.self) private var model
    let record: Record
    var lifted = false

    var body: some View {
        let selected = model.selection == record.id || model.marked.contains(record.id)
        let text = record["text"]?.stringValue ?? record.title
        let tint = model.cards[record.id]?.tint.flatMap(NoteTint.init(rawValue:)) ?? .warm
        if model.noteDraft?.id == record.id {
            NoteEditor()
        } else {
            NoteFace(selected: selected, lifted: lifted, tint: tint) {
                Text(text).font(.system(size: 13, weight: .semibold)).lineLimit(4)
            }
            .contentShape(Rectangle())
            .help("Double-click to edit")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Note: \(text)")
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { model.select(record.id) }
        }
    }
}

/// Return keeps the note, ⌥Return starts a new line. Whatever you typed is kept when you click away.
private struct NoteEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    @FocusState private var typing: Bool
    @State private var cursor: TextSelection?

    var body: some View {
        let text = Binding(get: { model.noteDraft?.text ?? "" }, set: { model.noteDraft?.text = $0 })
        let tint = model.noteDraft.flatMap { model.cards[$0.id]?.tint }.flatMap(NoteTint.init(rawValue:)) ?? .warm
        NoteFace(selected: true, tint: tint) {
            TextField("Write a note", text: text, selection: $cursor, axis: .vertical)
                .textFieldStyle(.plain).font(.system(size: 13, weight: .semibold)).lineLimit(1...4)
                .focused($typing)
                .onSubmit { model.saveNote(undo: undo) }
                .onExitCommand { model.saveNote(undo: undo) }
        }
        .onAppear { typing = true }
        // Taking the keyboard selects everything; start at the end instead, so typing adds to the note.
        .task {
            try? await Task.sleep(for: .milliseconds(60))
            if let now = model.noteDraft?.text, !now.isEmpty { cursor = TextSelection(insertionPoint: now.endIndex) }
        }
        .onChange(of: typing) { _, now in if !now { model.saveNote(undo: undo) } }
    }
}

/// A note that doesn't exist yet: it's only created once something has been typed.
struct DraftNote: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let draft = model.noteDraft, draft.isNew {
            let origin = model.canvasView.screen(draft.at)
            NoteEditor()
                .id(draft.id)
                .frame(width: CardState.defaultWidth, height: CardState.noteHeight)
                .scaleEffect(model.canvasView.zoom, anchor: .topLeading)
                .offset(x: origin.x, y: origin.y)
        }
    }
}

/// The tinted area around a group of cards, and the box drawn with Shift.
struct GroupBox_: View {
    @Environment(AppModel.self) private var model
    let rects: [String: CGRect]
    let drag: CanvasDrag?

    var body: some View {
        let group = model.marked.count > 1 ? model.marked.compactMap { rects[$0] } : []
        if let first = group.first {
            area(group.dropFirst().reduce(first) { $0.union($1) }.insetBy(dx: -14, dy: -14), dashed: false)
        }
        if case .marquee(let r) = drag { area(r, dashed: true) }
    }

    private func area(_ r: CGRect, dashed: Bool) -> some View {
        RoundedRectangle(cornerRadius: 10).fill(Theme.accent.opacity(0.07))
            .overlay { RoundedRectangle(cornerRadius: 10).stroke(Theme.accent.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: dashed ? [5, 4] : [])) }
            .frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY)
            .allowsHitTesting(false)
    }
}

// MARK: side panel

struct GroupInfo: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: -34) {
                ForEach(Array(model.marked.suffix(2).enumerated()), id: \.element) { i, id in
                    if let first = model.library.all[id].flatMap({ model.library.pictures(of: $0).first }) {
                        FilePicture(url: model.workspace?.thumbnailURL(of: first), side: 320)
                            .frame(width: 150, height: 96).clipShape(RoundedRectangle(cornerRadius: 8))
                            .rotationEffect(.degrees(i == 0 ? -4 : 4)).shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                    }
                }
            }.padding(.top, 8)
            Text("\(model.marked.count) cards selected").font(.system(size: 18, weight: .bold)).padding(.top, 18)
            Text("Removing them from this canvas keeps them in Library. Notes wait in the tray.")
                .font(.system(size: 12.5)).foregroundStyle(.secondary).padding(.top, 6).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// With no card selected: the frame or connection you picked, or the canvas itself.
struct CanvasInfo: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let notes = model.cardsInOrder.filter { $0.record.type == .note }.count
        if model.inGraph {
            let s = model.graph.summary
            text(model.game,
                 "\(s.pictures) pictures · \(s.rounds) rounds · \(s.decisions) decisions",
                 "Click a dot to see what it is and what it is tied to. Click a topic to show only that topic. Hover to light up its neighbours. Drag from one dot onto another to join them. Drag empty space to move around, pinch or ⌘-scroll to zoom, ⌘0 fits everything. Esc steps back.")
        } else if let id = model.selectedFrame, let frame = model.frames[id] {
            text(frame.title, count(model.cards(in: frame).count, "card"),
                 "Drag its name to move it with its cards. Double-click the name to rename it. ⌫ removes the frame and keeps the cards.")
        } else if let id = model.selectedLink, let link = model.links[id] {
            text(link.label.isEmpty ? "Connection" : link.label,
                 "\(model.library.all[link.from]?.title ?? "?") → \(model.library.all[link.to]?.title ?? "?")", "⌫ removes the line and keeps both cards.")
        } else {
            text(model.board?.title ?? "", [count(model.frames.count, "frame"), count(model.cardsInOrder.count - notes, "card"), count(notes, "note")].joined(separator: " · "),
                 "Double-click empty space to write a note. Shift-drag to select several cards. Zoomed out, double-click a frame to zoom to it. ⌘0 fits everything.")
        }
    }

    private func count(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

    private func text(_ title: String, _ detail: String, _ hint: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 20, weight: .bold))
            Text(detail).font(.system(size: 12.5).monospacedDigit())
            Text(hint).font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 4)
        }
        .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
    }
}

/// What a thing is connected to, and which way each line points.
struct ConnectionList: View {
    @Environment(AppModel.self) private var model
    let record: Record

    var body: some View {
        let connections = model.connections(of: record.id)
        if !connections.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Connections").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
                ForEach(connections, id: \.id) { c in
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Image(systemName: c.outgoing ? "arrow.up.right" : "arrow.down.left").foregroundStyle(.secondary)
                        if !c.label.isEmpty { Text(c.label).foregroundStyle(.secondary) }
                        Text(c.other.title).fontWeight(.medium).lineLimit(1)
                    }
                    .font(.system(size: 12.5))
                    .accessibilityElement(children: .combine)
                }
            }.padding(.top, 14)
        }
    }
}
