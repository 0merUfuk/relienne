import AppKit
import BoardCore
import SwiftUI

let canvasSpace = "canvas"

/// What the pointer is dragging. Distances are in canvas points, positions on screen.
enum CanvasDrag: Equatable {
    case cards([String], by: CGSize)
    case resizeCard(String, from: CardState, to: CGSize)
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
    @State private var snapGuides: [SnapGuide] = []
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
                    SnapGuidesLayer(guides: snapGuides)
                    LinkLabels(rects: screenRects)
                    DraftNote()
                    CardResizeHandles(rects: screenRects, drag: $drag)
                    ConnectHandles(rects: screenRects, hovered: $hovered, drag: $drag)
                    dropPreview
                }
                emptyState.frame(width: proxy.size.width, height: proxy.size.height)
                if model.board != nil { LinkBoxView(rects: screenRects, size: proxy.size) }
                CanvasTabs(maxWidth: max(180, proxy.size.width - 28)).padding(14)
                if model.board != nil {
                    let w = proxy.size.width
                    let h = proxy.size.height
                    let showMini = model.showMinimap && !model.cardsInOrder.isEmpty && w >= 780 && h >= 540
                    let tight = w < 420
                    let micro = w < 340
                    HStack(alignment: .bottom, spacing: tight ? 4 : 8) {
                        Tray(drag: $trayDrag, canvasHeight: h, availableWidth: w)
                        StudioControls(compact: w < 900, ultraCompact: w < 560, tight: tight)
                        Spacer(minLength: micro ? 2 : tight ? 4 : 8)
                        VStack(alignment: .trailing, spacing: 10) {
                            if showMini {
                                CanvasMinimap(compact: w < 1040)
                            }
                            ZoomControl(compact: w < 640, ultraCompact: tight, micro: micro, canShowMinimap: w >= 780 && h >= 540)
                        }
                    }
                    .padding(micro ? 6 : tight ? 8 : 14)
                    .frame(width: w, height: h, alignment: .bottom)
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
        .onKeyPress(.escape) { onCanvas { if model.selection != nil || !model.selectedCards.isEmpty { model.deselect() } else if model.canvasFocus { model.setCanvasFocus(false) } } }
        .onKeyPress("f") { onCanvas { model.toggleCanvasFocus() } }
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
        case .resizeCard(let target, _, let size) where target == id: r.size = size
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
                    var delta = CGSize(width: value.translation.width / zoom, height: value.translation.height / zoom)
                    let disableSnap = NSApp.currentEvent?.modifierFlags.contains(.command) == true
                    if group.count == 1, model.canvasSnap, !disableSnap, let st = model.cards[id] {
                        let base = model.rect(id, st)
                        let moving = CGRect(x: base.minX + delta.width, y: base.minY + delta.height, width: base.width, height: base.height)
                        let others = model.cardsInOrder.filter { $0.record.id != id }.map { model.rect($0.record.id, $0.state) }
                        let snapped = CanvasArrange.snap(moving: moving, to: others, threshold: max(4, 8 / zoom))
                        delta = CGSize(width: snapped.origin.x - base.minX, height: snapped.origin.y - base.minY)
                        snapGuides = snapped.guides
                    } else {
                        snapGuides = []
                    }
                    drag = .cards(group, by: delta)
                }
                .onEnded { _ in
                    if case .cards(let ids, let by) = drag { model.move(ids, by: by, undo: undo) }
                    drag = nil
                    snapGuides = []
                })
            .contextMenu { menu(for: card.record) }
            .scaleEffect(view.zoom, anchor: .topLeading)
            .offset(x: origin.x, y: origin.y)
            .zIndex(moving ? 1000 : 0)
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
            Button("Copy for Chat") { pick(); model.copyForChat(record) }
            if AppModel.webLink(record) != nil { Button("Open Decision Page") { pick(); model.openPage() } }
        }
        Divider()
        Button("Group in a Frame") { pick(); model.groupInFrame(undo: undo) }
        if group.count == 2 { Button("Connect") { model.connectSelected() } }
        if group.count > 1 {
            Button("Pack as Hero Bento") { model.packHeroBento(group, undo: undo) }
            Button("Pack Seamless Mosaic (PureRef)") { model.packSeamless(group, undo: undo) }
            Button("Pack in Columns") { model.packMasonry(group, undo: undo) }
            Button("Pack Tightly") { model.packShelves(group, undo: undo) }
            Button("Tidy Selection") { model.tidySelected(undo: undo) }
            Menu("Align") {
                ForEach(CanvasAlign.allCases, id: \.self) { mode in
                    Button(mode.rawValue) { model.alignSelected(mode, undo: undo) }
                }
            }
        }
        if record.type == .note || model.library.pictures(of: record).isEmpty {
            Menu("Card Color") {
                ForEach(NoteTint.allCases, id: \.self) { tint in
                    Button(tint.label) { pick(); model.setCardTint(group, tint: tint, undo: undo) }
                }
            }
        }
        Divider()
        Button("Bring to Front") { pick(); model.bringToFront(group, undo: undo) }
        Button("Send to Back") { pick(); model.sendToBack(group, undo: undo) }
        Divider()
        Button("Remove from Canvas") { pick(); model.removeSelected(undo: undo) }
    }

    private func matches(_ record: Record) -> Bool {
        Search.matches(record, Search.words(model.search))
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
                Label("An empty studio canvas", systemImage: "rectangle.dashed")
            } description: {
                Text("Build a visual wall of your game, drag pictures from the tray, or double-click to write a note.")
            } actions: {
                Button("Populate Art Direction Wall") { model.populateVisualWall(undo: undo) }.buttonStyle(.borderedProminent)
                Button("PureRef Seamless Wall") { model.populatePureRefMosaic(undo: undo) }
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
    @State private var hovering = false

    var body: some View {
        let pictures = model.library.pictures(of: record)
        let selected = model.selection == record.id || model.marked.contains(record.id)
        Group {
            if let first = pictures.first {
                if model.studioChrome {
                    studioTile(first: first, selected: selected, count: pictures.count)
                } else {
                    captionedTile(first: first, selected: selected)
                }
            } else {
                compactDecisionCard(selected: selected)
            }
        }
        .onHover { hovering = $0 }
        .contentShape(Rectangle())
        .help(record.title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(record.title), \(record.status?.rawValue ?? "")")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.selection = record.id }
    }

    private func studioTile(first: Record, selected: Bool, count: Int) -> some View {
        let locked = record.status == .locked
        let corner: CGFloat = model.sharpCorners ? 2.5 : 8.5
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        return FilePicture(url: model.workspace?.thumbnailURL(of: first), side: 900)
            .saturation(model.valueCheck ? 0 : 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(shape)
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 4) {
                    if count > 1 && record.type == .decision {
                        Text("\(count)").font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(.black.opacity(0.6), in: Capsule())
                    }
                    MediaMark(art: first, small: true, padded: false)
                }
                .padding(6)
            }
            .overlay(alignment: .bottomLeading) {
                // Rest state stays gallery-calm (whisper dot only for locked); full title reveals cleanly on hover/selection.
                if hovering || selected {
                    HStack(spacing: 6) {
                        if locked { Circle().fill(Theme.accent).frame(width: 6, height: 6) }
                        else if record.status == .chosen { Circle().strokeBorder(.white.opacity(0.85), lineWidth: 1.3).frame(width: 6, height: 6) }
                        Text(record.title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.black.opacity(0.70), in: Capsule())
                    .padding(6)
                    .transition(.opacity)
                } else if locked {
                    Circle().fill(Theme.accent).frame(width: 6, height: 6)
                        .overlay(Circle().stroke(.black.opacity(0.35), lineWidth: 0.7))
                        .padding(6)
                }
            }
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: corner + 2, style: .continuous).stroke(Theme.accent, lineWidth: 2.5).padding(-1.5)
                }
            }
            .shadow(color: .black.opacity(lifted ? 0.34 : 0.12), radius: lifted ? 18 : 5, y: lifted ? 10 : 2)
            .animation(.easeOut(duration: 0.12), value: hovering)
    }

    private func captionedTile(first: Record, selected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            FilePicture(url: model.workspace?.thumbnailURL(of: first), side: 900)
                .saturation(model.valueCheck ? 0 : 1)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: model.sharpCorners ? 2 : 6, style: .continuous))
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
        }
        .padding(8)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(lifted ? 0.28 : 0.10), radius: lifted ? 18 : 6, y: lifted ? 10 : 3)
    }

    private func compactDecisionCard(selected: Bool) -> some View {
        let locked = record.status == .locked
        let tint = model.cards[record.id]?.tint.flatMap(NoteTint.init(rawValue:)) ?? .warm
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(record.title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.primary).lineLimit(2)
                Spacer(minLength: 4)
                Pin(status: record.status)
            }
            if let quote = record["quote"]?.stringValue, !quote.isEmpty, quote != record.title {
                Text("“\(quote)”").font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.noteFill(tint), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(alignment: .leading) {
            if locked { Theme.accent.frame(width: 3).padding(.vertical, 8) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Theme.accent, lineWidth: 3).padding(-2)
            } else {
                RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.primary.opacity(0.12), lineWidth: 1)
            }
        }
        .shadow(color: .black.opacity(lifted ? 0.28 : 0.12), radius: lifted ? 16 : 5, y: lifted ? 8 : 2)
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
    @Environment(\.colorScheme) private var colorScheme
    var maxWidth: CGFloat = 900
    @State private var name = ""
    @FocusState private var typing: Bool

    var body: some View {
        if !model.boards.isEmpty {
            let dark = colorScheme == .dark
            let activeInk = dark ? Color.white : Color.black
            let idleInk = dark ? Color.white.opacity(0.68) : Color.black.opacity(0.62)
            HStack(spacing: 2) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(model.boards, id: \.id) { board in
                            if model.renaming == board.id {
                                TextField("Canvas name", text: $name)
                                    .textFieldStyle(.plain).font(.system(size: 12.5, weight: .semibold)).frame(width: 150)
                                    .padding(.horizontal, 12).padding(.vertical, 5)
                                    .background(Theme.pillActive, in: Capsule())
                                    .focused($typing)
                                    .onAppear { name = board.title; typing = true }
                                    .onSubmit { model.rename(board.id, to: name) }
                                    .onExitCommand { model.renaming = nil }
                                    .onChange(of: typing) { _, now in if !now && model.renaming == board.id { model.rename(board.id, to: name) } }
                            } else {
                                let on = board.id == model.boardID
                                Text(board.title)
                                    .font(.system(size: 12.5, weight: on ? .semibold : .medium))
                                    .foregroundStyle(on ? activeInk : idleInk)
                                    .lineLimit(1)
                                    .padding(.horizontal, 14).padding(.vertical, 5)
                                    .background(on ? Theme.pillActive : .clear, in: Capsule())
                                    .overlay {
                                        if on { Capsule().strokeBorder((dark ? Color.white : Color.black).opacity(0.10), lineWidth: 0.5) }
                                    }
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
                    }
                }
                .fixedSize(horizontal: true, vertical: true)
                .frame(maxWidth: max(100, maxWidth - 44))
                Button { model.newCanvas() } label: {
                    Image(systemName: "plus").font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(activeInk.opacity(0.85))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                }
                    .buttonStyle(.plain).help("New Canvas").accessibilityLabel("New Canvas")
            }
            .padding(3)
            .background(Theme.wall.opacity(0.84), in: Capsule())
            .glassEffect(.regular, in: Capsule())
        }
    }
}

/// Things that aren't on this canvas yet. Nothing is placed on your layout unless you put it there.
struct Tray: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.undoManager) private var undo
    @Binding var drag: TrayDrag?
    let canvasHeight: CGFloat
    var availableWidth: CGFloat = 1200
    @State private var showingAll = false

    private var maxThumbs: Int { availableWidth >= 1020 ? 4 : availableWidth >= 660 ? 2 : 0 }

    var body: some View {
        let items = model.trayItems
        let dark = colorScheme == .dark
        let ink = dark ? Color.white : Color.black
        let tight = availableWidth < 420
        let micro = availableWidth < 340
        HStack(spacing: micro ? 4 : tight ? 5 : 9) {
            if maxThumbs == 0 {
                Button { showingAll = true } label: {
                    HStack(spacing: micro ? 3 : 5) {
                        Image(systemName: "tray").foregroundStyle(ink.opacity(0.75))
                        Text(items.isEmpty ? "All" : "\(items.count)")
                            .font(.system(size: micro ? 11.5 : 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(ink)
                            .fixedSize()
                    }
                }
                .buttonStyle(.plain)
                .help("Show items not on this canvas")
                .popover(isPresented: $showingAll, arrowEdge: .top) { TrayList() }
            } else {
                Image(systemName: "tray").foregroundStyle(ink.opacity(0.72))
                if availableWidth >= 1080 {
                    Text(items.isEmpty ? "Everything is on this canvas" : "Not on this canvas" + (model.topic.map { " · \($0)" } ?? ""))
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(ink).fixedSize()
                }
                ForEach(items.prefix(maxThumbs), id: \.id) { item in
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
                if items.count > maxThumbs {
                    Button("+\(items.count - maxThumbs)") { showingAll = true }
                        .buttonStyle(.plain).font(.system(size: 12, weight: .medium).monospacedDigit()).foregroundStyle(ink.opacity(0.75)).fixedSize()
                        .help("Show everything that isn't on this canvas")
                        .popover(isPresented: $showingAll, arrowEdge: .top) { TrayList() }
                }
            }
        }
        .padding(.horizontal, micro ? 8 : tight ? 10 : maxThumbs == 0 ? 12 : 14).frame(height: micro ? 36 : maxThumbs == 0 ? 40 : 48)
        .background(Theme.wall.opacity(0.84), in: Capsule())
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
    @Environment(\.colorScheme) private var colorScheme
    var compact = false
    var ultraCompact = false
    var micro = false
    var canShowMinimap = true

    var body: some View {
        let dark = colorScheme == .dark
        let ink = dark ? Color.white : Color.black
        HStack(spacing: micro ? 4 : ultraCompact ? 6 : compact ? 8 : 12) {
            if !model.inGraph && canShowMinimap {
                Button { model.showMinimap.toggle() } label: {
                    Image(systemName: model.showMinimap ? "map.fill" : "map")
                        .foregroundStyle(model.showMinimap ? AnyShapeStyle(Theme.accentText) : AnyShapeStyle(ink.opacity(0.75)))
                }
                .help("Toggle Minimap")
                .accessibilityLabel("Toggle Minimap")
                Divider().frame(height: 16)
            }
            if !compact {
                Button { model.zoom(to: model.canvasView.zoom / 1.25) } label: { Image(systemName: "minus").foregroundStyle(ink.opacity(0.85)) }.help("Zoom Out (⌘−)").accessibilityLabel("Zoom Out")
            }
            Button { model.zoom(to: 1) } label: {
                Text("\(Int((model.canvasView.zoom * 100).rounded()))%").monospacedDigit().foregroundStyle(ink).frame(width: micro ? 34 : ultraCompact ? 36 : 40)
            }.help("Actual Size")
            if !compact {
                Button { model.zoom(to: model.canvasView.zoom * 1.25) } label: { Image(systemName: "plus").foregroundStyle(ink.opacity(0.85)) }.help("Zoom In (⌘+)").accessibilityLabel("Zoom In")
            }
            Button { model.zoomToFit() } label: { Image(systemName: "arrow.up.left.and.arrow.down.right").foregroundStyle(ink.opacity(0.85)) }.help("Zoom to Fit (⌘0)").accessibilityLabel("Zoom to Fit")
        }
        .buttonStyle(.plain).font(.system(size: micro ? 11.5 : 12.5, weight: .medium))
        .padding(.horizontal, micro ? 8 : ultraCompact ? 10 : compact ? 12 : 16).frame(height: micro ? 36 : 40)
        .background(Theme.wall.opacity(0.84), in: Capsule())
        .glassEffect(.regular, in: Capsule())
    }
}

/// Smart alignment guides drawn across matching card edges/centers during drag.
private struct SnapGuidesLayer: View {
    @Environment(AppModel.self) private var model
    let guides: [SnapGuide]

    var body: some View {
        if !guides.isEmpty {
            let view = model.canvasView
            Canvas { context, _ in
                for g in guides {
                    var path = Path()
                    if g.axis == .vertical {
                        let a = view.screen(CGPoint(x: g.position, y: g.start))
                        let b = view.screen(CGPoint(x: g.position, y: g.end))
                        path.move(to: a); path.addLine(to: b)
                    } else {
                        let a = view.screen(CGPoint(x: g.start, y: g.position))
                        let b = view.screen(CGPoint(x: g.end, y: g.position))
                        path.move(to: a); path.addLine(to: b)
                    }
                    context.stroke(path, with: .color(Theme.accent.opacity(0.85)), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
            .allowsHitTesting(false)
        }
    }
}

/// Corner resize handle for the single selected card on the studio canvas.
private struct CardResizeHandles: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    let rects: [String: CGRect]
    @Binding var drag: CanvasDrag?

    var body: some View {
        let single = model.selectedCards.count == 1 ? model.selectedCards.first : nil
        if let id = single, model.noteDraft == nil, let r = rects[id], r.width >= 56, r.height >= 36, let state = model.cards[id] {
            let handlePos = CGPoint(x: r.maxX, y: r.maxY)
            Circle()
                .fill(Theme.card)
                .overlay(Circle().strokeBorder(Theme.accent, lineWidth: 1.8))
                .frame(width: 10, height: 10)
                .padding(5)
                .contentShape(Circle())
                .position(handlePos)
                .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named(canvasSpace))
                    .onChanged { value in
                        let zoom = model.canvasView.zoom
                        let base = model.rect(id, state)
                        let newW = max(CardState.minWidth, min(CardState.maxWidth, base.width + value.translation.width / zoom))
                        let freeAspect = NSApp.currentEvent?.modifierFlags.contains(.option) == true || model.library.all[id]?.type == .note
                        let ratio = base.height > 0 ? base.width / base.height : (16.0 / 9.0)
                        let newH = freeAspect
                            ? max(48.0, base.height + value.translation.height / zoom)
                            : max(48.0, (newW / ratio).rounded())
                        drag = .resizeCard(id, from: state, to: CGSize(width: newW.rounded(), height: newH))
                    }
                    .onEnded { _ in
                        if case .resizeCard(let target, _, let size) = drag {
                            model.resizeCard(target, to: size, undo: undo)
                        }
                        drag = nil
                    })
                .help("Drag to resize (hold ⌥ for free aspect)")
        }
    }
}

/// Studio Wall controls next to Tray: Minimal Chrome toggle, Snap toggle, Pack & Populate.
private struct StudioControls: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.undoManager) private var undo
    var compact = false
    var ultraCompact = false
    var tight = false

    var body: some View {
        @Bindable var model = model
        let dark = colorScheme == .dark
        let ink = dark ? Color.white : Color.black
        HStack(spacing: tight ? 7 : ultraCompact ? 8 : 10) {
            Menu {
                Button("Populate Art Direction Wall (Hero Bento)") { model.populateVisualWall(undo: undo) }
                Button("Populate PureRef Seamless Wall") { model.populatePureRefMosaic(undo: undo) }
                if model.selectedCards.count > 1 {
                    Divider()
                    Button("Pack Selection as Hero Bento") { model.packHeroBento(model.selectedCards, undo: undo) }
                    Button("Pack Selection Seamless (PureRef)") { model.packSeamless(model.selectedCards, undo: undo) }
                    Button("Pack Selection in Columns") { model.packMasonry(model.selectedCards, undo: undo) }
                    Button("Pack Selection Tightly") { model.packShelves(model.selectedCards, undo: undo) }
                } else if model.cardsInOrder.count > 1 {
                    Divider()
                    Button("Pack Canvas as Hero Bento") { model.packHeroBento(model.cardsInOrder.map(\.record.id), undo: undo) }
                    Button("Pack Canvas Seamless (PureRef)") { model.packSeamless(model.cardsInOrder.map(\.record.id), undo: undo) }
                    Button("Pack Canvas in Columns") { model.packMasonry(model.cardsInOrder.map(\.record.id), undo: undo) }
                    Button("Pack Canvas Tightly") { model.packShelves(model.cardsInOrder.map(\.record.id), undo: undo) }
                }
                if !model.library.topics().isEmpty {
                    Divider()
                    Menu("Add a Topic…") {
                        ForEach(model.library.topics().filter { $0.decided > 0 }, id: \.name) { t in
                            Button("\(t.name) · \(t.decided)") { model.addTopic(t.name, undo: undo) }
                        }
                    }
                }
            } label: {
                if ultraCompact {
                    Image(systemName: "square.grid.2x2").foregroundStyle(ink.opacity(0.85))
                } else {
                    Label("Wall", systemImage: "square.grid.2x2").foregroundStyle(ink)
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Populate visual wall or pack cards")
            .accessibilityLabel("Wall")

            Divider().frame(height: 16)

            Button { model.toggleCanvasFocus() } label: {
                Image(systemName: model.canvasFocus ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .foregroundStyle(model.canvasFocus ? AnyShapeStyle(Theme.accentText) : AnyShapeStyle(ink.opacity(0.75)))
            }
            .buttonStyle(.plain)
            .help("Toggle Full-Canvas Focus Mode (F)")

            if compact {
                Menu {
                    Toggle("Clean Gallery Tiles", isOn: $model.studioChrome)
                    Toggle("Sharp PureRef Corners", isOn: $model.sharpCorners)
                    Toggle("Value Check (Grayscale)", isOn: $model.valueCheck)
                    Toggle("Smart Alignment Guides", isOn: $model.canvasSnap)
                } label: {
                    Image(systemName: "slider.horizontal.3").foregroundStyle(ink.opacity(0.75))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Canvas Display Options")
            } else {
                Button { model.studioChrome.toggle() } label: {
                    Image(systemName: model.studioChrome ? "photo.on.rectangle" : "rectangle.bottomthird.inset.filled")
                        .foregroundStyle(model.studioChrome ? AnyShapeStyle(Theme.accentText) : AnyShapeStyle(ink.opacity(0.75)))
                }
                .buttonStyle(.plain)
                .help(model.studioChrome ? "Clean gallery tiles (click for Captions)" : "Captions visible (click for Clean tiles)")

                Button { model.sharpCorners.toggle() } label: {
                    Image(systemName: model.sharpCorners ? "square" : "app")
                        .foregroundStyle(model.sharpCorners ? AnyShapeStyle(Theme.accentText) : AnyShapeStyle(ink.opacity(0.75)))
                }
                .buttonStyle(.plain)
                .help(model.sharpCorners ? "Sharp PureRef corners (click for Rounded)" : "Rounded corners (click for Sharp)")

                Button { model.valueCheck.toggle() } label: {
                    Image(systemName: "circle.lefthalf.striped.horizontal")
                        .foregroundStyle(model.valueCheck ? AnyShapeStyle(Theme.accentText) : AnyShapeStyle(ink.opacity(0.75)))
                }
                .buttonStyle(.plain)
                .help("Value Check (Grayscale)")

                Button { model.canvasSnap.toggle() } label: {
                    Image(systemName: "align.horizontal.left")
                        .foregroundStyle(model.canvasSnap ? AnyShapeStyle(Theme.accentText) : AnyShapeStyle(ink.opacity(0.75)))
                }
                .buttonStyle(.plain)
                .help("Toggle smart alignment guides (hold ⌘ to bypass)")
            }
        }
        .font(.system(size: tight ? 11.5 : 12, weight: .medium))
        .padding(.horizontal, tight ? 8 : 14).frame(height: tight ? 36 : 40)
        .background(Theme.wall.opacity(0.84), in: Capsule())
        .glassEffect(.regular, in: Capsule())
    }
}

/// Interactive corner minimap showing frames, cards, and viewport rectangle for navigating large boards.
private struct CanvasMinimap: View {
    @Environment(AppModel.self) private var model
    var compact = false
    private var mapSize: CGSize { compact ? CGSize(width: 138, height: 88) : CGSize(width: 172, height: 110) }

    var body: some View {
        if let content = model.contentBounds {
            let padded = content.insetBy(dx: -80, dy: -80)
            let scale = min(mapSize.width / max(padded.width, 1), mapSize.height / max(padded.height, 1))
            let drawW = padded.width * scale, drawH = padded.height * scale
            let offX = (mapSize.width - drawW) / 2, offY = (mapSize.height - drawH) / 2
            let view = model.canvasView
            let vp = CGRect(
                origin: view.canvas(.zero),
                size: CGSize(width: model.canvasSize.width / view.zoom, height: model.canvasSize.height / view.zoom)
            )
            let vpMini = CGRect(
                x: offX + (vp.minX - padded.minX) * scale,
                y: offY + (vp.minY - padded.minY) * scale,
                width: max(8, vp.width * scale),
                height: max(8, vp.height * scale)
            )

            Canvas { ctx, _ in
                for (_, frame) in model.frames {
                    let r = CGRect(
                        x: offX + (frame.x - padded.minX) * scale,
                        y: offY + (frame.y - padded.minY) * scale,
                        width: max(4, frame.width * scale),
                        height: max(4, frame.height * scale)
                    )
                    ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(.primary.opacity(0.06)))
                    ctx.stroke(Path(roundedRect: r, cornerRadius: 2), with: .color(.primary.opacity(0.18)), lineWidth: 0.6)
                }
                for item in model.cardsInOrder {
                    let cr = model.rect(item.record.id, item.state)
                    let r = CGRect(
                        x: offX + (cr.minX - padded.minX) * scale,
                        y: offY + (cr.minY - padded.minY) * scale,
                        width: max(2.5, cr.width * scale),
                        height: max(2.5, cr.height * scale)
                    )
                    let isSel = model.selection == item.record.id || model.marked.contains(item.record.id)
                    let c: Color = isSel || item.record.status == .locked ? Theme.accent : .primary.opacity(0.38)
                    ctx.fill(Path(roundedRect: r, cornerRadius: 1), with: .color(c))
                }
                let bounds = CGRect(origin: .zero, size: mapSize).insetBy(dx: 1.5, dy: 1.5)
                let clampedVP = vpMini.intersection(bounds)
                if !clampedVP.isNull && clampedVP.width > 1 && clampedVP.height > 1 {
                    ctx.fill(Path(roundedRect: clampedVP, cornerRadius: 2.5), with: .color(Theme.accent.opacity(0.08)))
                    ctx.stroke(Path(roundedRect: clampedVP, cornerRadius: 2.5), with: .color(Theme.accent.opacity(0.85)), lineWidth: 1.2)
                }
            }
            .frame(width: mapSize.width, height: mapSize.height)
            .clipped()
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let targetCanvas = CGPoint(
                        x: padded.minX + (value.location.x - offX) / scale,
                        y: padded.minY + (value.location.y - offY) / scale
                    )
                    let newOffset = CGSize(
                        width: model.canvasSize.width / 2 - targetCanvas.x * view.zoom,
                        height: model.canvasSize.height / 2 - targetCanvas.y * view.zoom
                    )
                    model.setCanvasView(CanvasView(zoom: view.zoom, offset: newOffset))
                })
            .padding(6)
            .background(Theme.card.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.primary.opacity(0.10), lineWidth: 1))
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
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
