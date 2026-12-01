import AppKit
import BoardCore
import SwiftUI

let canvasSpace = "canvas"

/// What the pointer is dragging. Distances are in canvas points, positions on screen.
enum CanvasDrag: Equatable {
    case cards([String], by: CGSize)
    case frame(String, held: [String], by: CGSize)
    case resize(String, by: CGSize)
    case marquee(CGRect)
    case connect(String, to: CGPoint)
}

/// A thing being dragged up from the tray; `at` is where the pointer is, in the window's part of the canvas.
struct TrayDrag: Equatable {
    let id: String
    var at: CGPoint
}

struct CanvasScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    @FocusState private var focused: Bool
    @State private var panStart: CanvasView?
    @State private var pinchStart: CanvasView?
    @State private var drag: CanvasDrag?
    @State private var trayDrag: TrayDrag?
    @State private var hovered: String?

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                background
                if model.board != nil {
                    FrameLayer(drag: $drag, focus: { focused = true })
                    LinkLayer(rects: screenRects, drag: drag)
                    GroupBox_(rects: screenRects, drag: drag)
                    cardLayer
                    LinkLabels(rects: screenRects)
                    DraftNote()
                    ConnectHandles(rects: screenRects, hovered: $hovered, drag: $drag)
                    dropPreview
                }
                emptyState.frame(width: proxy.size.width, height: proxy.size.height)
                if model.board != nil { LinkBoxView(rects: screenRects, size: proxy.size) }
                CanvasTabs().padding(14)
                if model.board != nil {
                    HStack(alignment: .bottom) {
                        Tray(drag: $trayDrag, canvasHeight: proxy.size.height)
                        Spacer(minLength: 12)
                        ZoomControl()
                    }
                    .padding(14)
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .coordinateSpace(name: canvasSpace)
            .clipped()
            .background(ScrollCatcher { delta, point, zooming in
                if zooming { model.zoom(to: model.canvasView.zoom * (1 + delta.height * 0.01), around: point) }
                else { model.setCanvasView(model.canvasView.panned(by: delta)) }
            })
            .simultaneousGesture(MagnifyGesture()
                .onChanged { value in
                    let start = pinchStart ?? model.canvasView
                    pinchStart = start
                    model.setCanvasView(start.zoomed(to: start.zoom * value.magnification, around: value.startLocation))
                }
                .onEnded { _ in pinchStart = nil })
            .onChange(of: proxy.size, initial: true) { _, size in model.canvasSize = size; fitIfNew() }
            .onChange(of: model.boardID) { _, _ in fitIfNew() }
        }
        .focusable().focused($focused).focusEffectDisabled()
        .onAppear { focused = true }
        .onChange(of: undo, initial: true) { _, history in model.canvasUndo = history }
        .onChange(of: model.selection) { _, _ in if !model.isTyping { focused = true } }
        .onChange(of: model.isTyping) { _, typing in if !typing { focused = true } }
        // The canvas's keys. They also hear the name box inside it, so each one stands aside while a name is typed.
        .onKeyPress(.space) { onCanvas { model.toggleQuickLook() } }
        .onKeyPress(.return) { guard let id = model.selection, model.cards[id] != nil else { return .ignored }; return onCanvas { open(id) } }
        .onKeyPress(keys: [.delete, .deleteForward]) { _ in onCanvas { model.removeSelected(undo: undo) } }
        .onDeleteCommand { _ = onCanvas { model.removeSelected(undo: undo) } }
        .onKeyPress(.escape) { onCanvas { model.deselect() } }
    }

    /// Return or a double-click: a note opens for writing, anything else opens in Library.
    private func open(_ id: String) {
        if model.library.all[id]?.type == .note { model.editNote(id) } else { model.showInLibrary(id) }
    }

    /// Where every card is on screen right now, including while it's being dragged.
    private var screenRects: [String: CGRect] {
        let view = model.canvasView
        return Dictionary(uniqueKeysWithValues: model.cardsInOrder.map { ($0.record.id, view.screen(liveRect($0.record.id, $0.state))) })
    }

    private func liveRect(_ id: String, _ state: CardState) -> CGRect {
        var r = model.rect(id, state)
        switch drag {
        case .cards(let ids, let by) where ids.contains(id): r.origin.x += by.width; r.origin.y += by.height
        case .frame(_, let held, let by) where held.contains(id): r.origin.x += by.width; r.origin.y += by.height
        default: break
        }
        return r
    }

    private func onCanvas(_ act: () -> Void) -> KeyPress.Result {
        guard !model.isTyping else { return .ignored }
        act()
        return .handled
    }

    /// A canvas opened for the first time shows all of its cards.
    private func fitIfNew() {
        if let id = model.boardID, model.canvasViews[id] == nil, model.canvasSize.width > 0 { model.zoomToFit() }
    }

    private var background: some View {
        DotGrid(view: model.canvasView)
            .background(Theme.wall)
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .named(canvasSpace)) { point in clickedEmpty(at: point) }
            .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named(canvasSpace))
                .onChanged { value in
                    // Shift draws a box around cards; otherwise the canvas moves.
                    if case .marquee = drag { drag = .marquee(box(value)) }
                    else if panStart == nil && NSApp.currentEvent?.modifierFlags.contains(.shift) == true { drag = .marquee(box(value)) }
                    else {
                        let start = panStart ?? model.canvasView
                        panStart = start
                        model.setCanvasView(start.panned(by: value.translation))
                    }
                }
                .onEnded { _ in
                    if case .marquee(let area) = drag {
                        let rects = screenRects
                        model.setGroup(model.cardsInOrder.map(\.record.id).filter { rects[$0]?.intersects(area) == true }
                            .sorted { (rects[$0]!.minY, rects[$0]!.minX) < (rects[$1]!.minY, rects[$1]!.minX) })
                        drag = nil
                    }
                    panStart = nil
                })
    }

    private func box(_ value: DragGesture.Value) -> CGRect {
        CGRect(x: min(value.startLocation.x, value.location.x), y: min(value.startLocation.y, value.location.y),
               width: abs(value.translation.width), height: abs(value.translation.height))
    }

    private func clickedEmpty(at point: CGPoint) {
        focused = true
        if model.noteDraft != nil { model.saveNote(undo: undo); return }
        if model.linkBox != nil { model.linkBox = nil; return }
        model.renaming = nil; model.renamingFrame = nil
        let spot = model.canvasView.canvas(point)
        guard NSApp.currentEvent?.clickCount == 2, model.board != nil else { model.deselect(); return }
        // Zoomed out, a double-click on a frame brings you to it. Up close it writes a note.
        let under = model.frames.filter { $0.value.rect.contains(spot) }.min { $0.value.width * $0.value.height < $1.value.width * $1.value.height }
        if model.canvasView.zoom < 0.8, let under { model.zoomToFrame(under.key) }
        else { model.newNote(at: CGPoint(x: spot.x - CardState.defaultWidth / 2, y: spot.y - 28)) }
    }

    private var cardLayer: some View {
        let view = model.canvasView
        return ForEach(model.cardsInOrder, id: \.record.id) { card in
            let id = card.record.id
            let frame = liveRect(id, card.state)
            let moving = frame.origin != model.rect(id, card.state).origin
            let origin = view.screen(frame.origin)
            return Group {
                if card.record.type == .note { NoteCard(record: card.record, lifted: moving) }
                else { CanvasCard(record: card.record, lifted: moving) }
            }
            .frame(width: frame.width, height: frame.height)
            .opacity(matches(card.record) ? 1 : 0.25)
            .onTapGesture {
                focused = true
                if model.noteDraft?.id == id { return }
                model.saveNote(undo: undo); model.linkBox = nil
                let keys = NSApp.currentEvent?.modifierFlags ?? []
                if keys.contains(.shift) || keys.contains(.command) { model.toggle(id); return }
                model.marked = []; model.select(id)
                if NSApp.currentEvent?.clickCount == 2 { open(id) }
            }
            .onHover { inside in hover(id, inside) }
            .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named(canvasSpace))
                .onChanged { value in
                    if drag == nil {
                        model.saveNote(undo: undo); model.linkBox = nil
                        if !model.selectedCards.contains(id) { model.marked = []; model.select(id) }
                        focused = true
                    }
                    let zoom = model.canvasView.zoom
                    let group = model.selectedCards.contains(id) ? model.selectedCards : [id]
                    drag = .cards(group, by: CGSize(width: value.translation.width / zoom, height: value.translation.height / zoom))
                }
                .onEnded { _ in
                    if case .cards(let ids, let by) = drag { model.move(ids, by: by, undo: undo) }
                    drag = nil
                })
            .contextMenu { menu(for: card.record) }
            .scaleEffect(view.zoom, anchor: .topLeading)
            .offset(x: origin.x, y: origin.y)
            .zIndex(moving ? 1 : 0)
        }
    }

    private func hover(_ id: String, _ inside: Bool) {
        if inside { hovered = id; return }
        // The dots sit on the card's edge, so leaving waits a moment before they go.
        Task { try? await Task.sleep(for: .milliseconds(350)); if hovered == id, drag == nil { hovered = nil } }
    }

    /// Right-clicking a card in a group acts on the group; any other card acts alone.
    @ViewBuilder private func menu(for record: Record) -> some View {
        let id = record.id
        let group = model.selectedCards.contains(id) ? model.selectedCards : [id]
        let pick = { if !model.selectedCards.contains(id) { model.marked = []; model.select(id) } }
        if record.type == .note {
            Button("Edit Note") { pick(); model.editNote(id) }
        } else {
            Button("Show in Library") { model.showInLibrary(id) }
            Button("Quick Look") { pick(); model.toggleQuickLook() }
            Button("Show in Finder") { pick(); model.revealSelection() }
            if AppModel.webLink(record) != nil { Button("Open Decision Page") { pick(); model.openPage() } }
        }
        Divider()
        Button("Group in a Frame") { pick(); model.groupInFrame(undo: undo) }
        if group.count == 2 { Button("Connect") { model.connectSelected() } }
        if group.count > 1 { Button("Tidy Selection") { model.tidySelected(undo: undo) } }
        Divider()
        Button("Remove from Canvas") { pick(); model.removeSelected(undo: undo) }
    }

    private func matches(_ record: Record) -> Bool {
        model.search.isEmpty || [record.title, record["quote"]?.stringValue, record["text"]?.stringValue, record["iteration"]?.stringValue]
            .compactMap { $0 }.contains { $0.localizedCaseInsensitiveContains(model.search) }
    }

    /// Where the card being dragged from the tray would land, and the card itself under the pointer.
    @ViewBuilder private var dropPreview: some View {
        if let trayDrag, let record = model.library.all[trayDrag.id] {
            let width = CardState.defaultWidth, height = CardState.height(width: width), zoom = model.canvasView.zoom
            let corner = CGPoint(x: trayDrag.at.x - width * zoom / 2, y: trayDrag.at.y - height * zoom / 2)
            RoundedRectangle(cornerRadius: 12 * zoom)
                .fill(Theme.accent.opacity(0.07))
                .overlay { RoundedRectangle(cornerRadius: 12 * zoom).strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [8, 6])) }
                .frame(width: width * zoom, height: height * zoom)
                .offset(x: corner.x, y: corner.y)
                .allowsHitTesting(false)
            CanvasCard(record: record, lifted: true)
                .frame(width: width, height: height)
                .rotationEffect(.degrees(-2.5))
                .scaleEffect(zoom, anchor: .topLeading)
                .offset(x: corner.x + 18, y: corner.y + 22)
                .opacity(0.95)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder private var emptyState: some View {
        if model.board == nil {
            ContentUnavailableView {
                Label("No canvases yet", systemImage: "point.3.connected.trianglepath.dotted")
            } description: {
                Text("A canvas is a free space where you arrange the same things you see in Library.")
            } actions: {
                Button("New Canvas") { model.newCanvas() }.buttonStyle(.borderedProminent)
            }
        } else if model.cardsInOrder.isEmpty && model.frames.isEmpty && model.noteDraft == nil && trayDrag == nil {
            ContentUnavailableView {
                Label("An empty canvas", systemImage: "rectangle.dashed")
            } description: {
                Text("Drag pictures up from the tray, or double-click to write a note.")
            } actions: {
                Button("New Note") { model.newNote() }
                Menu("Add a Whole Topic…") {
                    ForEach(model.library.topics().filter { $0.decided > 0 }, id: \.name) { topic in
                        Button("\(topic.name) · \(topic.decided)") { model.addTopic(topic.name, undo: undo) }
                    }
                }.fixedSize()
            }
        }
    }
}

struct DotGrid: View {
    let view: CanvasView

    var body: some View {
        Canvas { context, size in
            var step = 24 * view.zoom
            while step < 14 { step *= 2 }
            var x = view.offset.width.truncatingRemainder(dividingBy: step)
            let top = view.offset.height.truncatingRemainder(dividingBy: step)
            var dots = Path()
            while x < size.width {
                var y = top
                while y < size.height { dots.addEllipse(in: CGRect(x: x, y: y, width: 1.8, height: 1.8)); y += step }
                x += step
            }
            context.fill(dots, with: .color(.primary.opacity(0.13)))
        }
        .accessibilityHidden(true)
    }
}

struct CanvasCard: View {
    @Environment(AppModel.self) private var model
    let record: Record
    var lifted = false

    var body: some View {
        let pictures = model.library.pictures(of: record)
        let selected = model.selection == record.id || model.marked.contains(record.id)
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if let first = pictures.first {
                    FilePicture(url: model.workspace?.thumbnailURL(of: first))
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Image(systemName: "text.quote").foregroundStyle(.tertiary)
                        Text(record["quote"]?.stringValue.map { "“\($0)”" } ?? record.title)
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary).lineLimit(3)
                    }
                    .padding(11).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(Color.primary.opacity(0.05))
                }
            }
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay { if selected { RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.accent, lineWidth: 3).padding(-3.5) } }
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(record.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(facts).font(Theme.fact).foregroundStyle(.tertiary).lineLimit(1)
                }
                Spacer(minLength: 2)
                Pin(status: record.status)
            }
            .padding(.horizontal, 2).padding(.top, 8)
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(lifted ? 0.28 : 0.10), radius: lifted ? 18 : 6, y: lifted ? 10 : 3)
        .contentShape(Rectangle())
        .help(record.title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(record.title), \(record.status?.rawValue ?? "")")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.selection = record.id }
    }

    private var facts: String {
        let iteration = record["iteration"]?.stringValue ?? model.library.pictures(of: record).first?["iteration"]?.stringValue
        let day = record.type == .art ? nil : shortDay(record["decidedOn"]?.stringValue)
        return [iteration, day].compactMap { $0 }.joined(separator: " · ")
    }
}

/// The names of the canvases, top left. Double-click one to rename it.
struct CanvasTabs: View {
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @FocusState private var typing: Bool

    var body: some View {
        if !model.boards.isEmpty {
            HStack(spacing: 2) {
                ForEach(model.boards, id: \.id) { board in
                    if model.renaming == board.id {
                        TextField("Canvas name", text: $name)
                            .textFieldStyle(.plain).font(.system(size: 12.5, weight: .semibold)).frame(width: 150)
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .background(Theme.card, in: Capsule())
                            .focused($typing)
                            .onAppear { name = board.title; typing = true }
                            .onSubmit { model.rename(board.id, to: name) }
                            .onExitCommand { model.renaming = nil }
                            .onChange(of: typing) { _, now in if !now && model.renaming == board.id { model.rename(board.id, to: name) } }
                    } else {
                        let on = board.id == model.boardID
                        Text(board.title)
                            .font(.system(size: 12.5, weight: on ? .semibold : .medium)).lineLimit(1)
                            .padding(.horizontal, 14).padding(.vertical, 5)
                            .background(on ? Theme.card : .clear, in: Capsule())
                            .contentShape(Capsule())
                            .onTapGesture {
                                model.openCanvas(board.id)
                                if NSApp.currentEvent?.clickCount == 2 { model.renaming = board.id }
                            }
                            .contextMenu {
                                Button("Rename") { model.openCanvas(board.id); model.renaming = board.id }
                                Button("Remove Empty Canvas") { model.removeCanvas(board.id) }.disabled(!model.canRemove(board.id))
                            }
                            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                    }
                }
                Button { model.newCanvas() } label: { Image(systemName: "plus").font(.system(size: 12, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 5) }
                    .buttonStyle(.plain).help("New Canvas").accessibilityLabel("New Canvas")
            }
            .padding(3)
            .glassEffect(.regular, in: Capsule())
        }
    }
}

/// Things that aren't on this canvas yet. Nothing is placed on your layout unless you put it there.
struct Tray: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    @Binding var drag: TrayDrag?
    let canvasHeight: CGFloat
    @State private var showingAll = false

    var body: some View {
        let items = model.trayItems
        HStack(spacing: 9) {
            Image(systemName: "tray").foregroundStyle(.secondary)
            Text(items.isEmpty ? "Everything is on this canvas" : "Not on this canvas" + (model.topic.map { " · \($0)" } ?? ""))
                .font(.system(size: 12, weight: .semibold)).fixedSize()
            ForEach(items.prefix(4), id: \.id) { item in
                TrayThumb(record: item)
                    .opacity(drag?.id == item.id ? 0.35 : 1)
                    .onTapGesture {
                        model.selection = item.id
                        if NSApp.currentEvent?.clickCount == 2 { model.place(item.id, near: model.centreSpot, undo: undo) }
                    }
                    .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .named(canvasSpace))
                        .onChanged { value in
                            if drag == nil { model.selection = item.id }
                            drag = TrayDrag(id: item.id, at: value.location)
                        }
                        .onEnded { value in
                            // Letting go back over the tray cancels.
                            if value.location.y < canvasHeight - 76 {
                                let width = CardState.defaultWidth, middle = model.canvasView.canvas(value.location)
                                model.place(item.id, near: CGPoint(x: middle.x - width / 2, y: middle.y - CardState.height(width: width) / 2), exactly: true, undo: undo)
                            }
                            drag = nil
                        })
            }
            if items.count > 4 {
                Button("+\(items.count - 4)") { showingAll = true }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .medium).monospacedDigit()).foregroundStyle(.secondary).fixedSize()
                    .help("Show everything that isn't on this canvas")
                    .popover(isPresented: $showingAll, arrowEdge: .top) { TrayList() }
            }
        }
        .padding(.horizontal, 14).frame(height: 48)
        .glassEffect(.regular, in: Capsule())
    }
}

struct TrayThumb: View {
    @Environment(AppModel.self) private var model
    let record: Record

    var body: some View {
        Group {
            if let first = model.library.pictures(of: record).first {
                FilePicture(url: model.workspace?.thumbnailURL(of: first), side: 200)
            } else {
                Text(record.title).font(.system(size: 8, weight: .medium)).foregroundStyle(.secondary).lineLimit(3)
                    .padding(4).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(Color.primary.opacity(0.08))
            }
        }
        .frame(width: 54, height: 33)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay { if model.selection == record.id { RoundedRectangle(cornerRadius: 7).stroke(Theme.accent, lineWidth: 2).padding(-3) } }
        .contentShape(Rectangle())
        .help(record.title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(record.title)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Put on canvas") { model.place(record.id, near: model.centreSpot, undo: nil) }
    }
}

/// Everything not on the canvas, as a list to pick from.
private struct TrayList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Click to put it in the middle of the canvas").font(.system(size: 11.5)).foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(model.trayItems, id: \.id) { item in
                        Button { model.place(item.id, near: model.centreSpot, undo: undo) } label: {
                            HStack(spacing: 10) {
                                TrayThumb(record: item).allowsHitTesting(false)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                                    if item.type == .note { Text("Note").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary) }
                                    else { Pin(status: item.status) }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 3).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }.padding(3)
            }
        }
        .padding(12).frame(width: 320, height: 380)
    }
}

struct ZoomControl: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 12) {
            Button { model.zoom(to: model.canvasView.zoom / 1.25) } label: { Image(systemName: "minus") }.help("Zoom Out (⌘−)").accessibilityLabel("Zoom Out")
            Button { model.zoom(to: 1) } label: { Text("\(Int((model.canvasView.zoom * 100).rounded()))%").monospacedDigit().frame(width: 42) }.help("Actual Size")
            Button { model.zoom(to: model.canvasView.zoom * 1.25) } label: { Image(systemName: "plus") }.help("Zoom In (⌘+)").accessibilityLabel("Zoom In")
            Button { model.zoomToFit() } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }.help("Zoom to Fit (⌘0)").accessibilityLabel("Zoom to Fit")
        }
        .buttonStyle(.plain).font(.system(size: 12.5, weight: .medium))
        .padding(.horizontal, 16).frame(height: 40)
        .glassEffect(.regular, in: Capsule())
    }
}

/// Two-finger scrolling pans the canvas; with ⌘ it zooms. SwiftUI has no scroll wheel events of its own.
struct ScrollCatcher: NSViewRepresentable {
    /// Movement in points, the pointer from the top left, and whether ⌘ is held.
    let scrolled: (CGSize, CGPoint, Bool) -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.scrolled = scrolled }
    static func dismantleNSView(_ view: Catcher, coordinator: ()) { view.stop() }

    final class Catcher: NSView {
        var scrolled: ((CGSize, CGPoint, Bool) -> Void)?
        private var monitor: Any?
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, event.window === self.window else { return event }
                let point = self.convert(event.locationInWindow, from: nil)
                guard self.bounds.contains(point) else { return event }
                let scale: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 10
                self.scrolled?(CGSize(width: event.scrollingDeltaX * scale, height: event.scrollingDeltaY * scale), point, event.modifierFlags.contains(.command))
                return nil
            }
        }
        func stop() { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
    }
}
