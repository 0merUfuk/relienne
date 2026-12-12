import BoardCore
import Foundation

/// A note being written: either a new one at a spot on the canvas, or one that already exists.
struct NoteDraft: Equatable {
    let id: String
    let isNew: Bool
    var at: CGPoint
    var text: String
    /// What the note said when you started, so a change made meanwhile is never overwritten.
    var was = ""
}

/// The little box where a connection gets its words.
struct LinkBox: Equatable {
    /// `nil` while the connection doesn't exist yet.
    let id: String?
    let from: String, to: String
    var label: String
    var was: LinkState?
}

extension AppModel {
    var board: Record? { boards.first { $0.id == boardID } }
    var cards: [String: CardState] { boardID.flatMap { layouts[$0] } ?? [:] }
    var frames: [String: FrameState] { boardID.flatMap { frameLayouts[$0] } ?? [:] }
    var canvasView: CanvasView { inGraph ? (inAround ? (aroundOverride ?? aroundHome) : inOutline ? (aroundOverride ?? outlineHome) : graphView ?? CanvasView()) : boardID.flatMap { canvasViews[$0] } ?? CanvasView() }
    var inGraph: Bool { kind == .canvas && canvasMode == .graph }
    /// While a name, note or label is being typed, the canvas's own keys stand aside.
    var isTyping: Bool { renaming != nil || renamingFrame != nil || noteDraft != nil || linkBox != nil }

    func canvases(showing item: String) -> [String] { boards.filter { layouts[$0.id]?[item] != nil }.map(\.title) }

    /// Where a card is on the canvas. Notes are shorter than picture cards.
    func rect(_ item: String, _ state: CardState) -> CGRect {
        var r = state.frame
        if library.all[item]?.type == .note { r.size.height = CardState.noteHeight }
        return r
    }

    /// Cards from back to front: the last one put down is drawn last. Anything whose item is gone or put away isn't drawn.
    var cardsInOrder: [(record: Record, state: CardState)] {
        let board = boardID ?? ""
        return cards.compactMap { id, state in library.all[id].flatMap { $0.isArchived ? nil : ($0, state) } }
            .sorted { (touched["\(board)/\($0.0.id)"] ?? "", $0.0.id) < (touched["\(board)/\($1.0.id)"] ?? "", $1.0.id) }
    }

    /// Connections whose two ends are both on the open canvas.
    var linksHere: [(id: String, link: LinkState)] {
        links.filter { cards[$0.value.from] != nil && cards[$0.value.to] != nil }.map { ($0.key, $0.value) }.sorted { $0.0 < $1.0 }
    }

    /// The cards that actions apply to: a group, or the one selected card if it's on this canvas.
    var selectedCards: [String] {
        if marked.count > 1 { return marked.filter { cards[$0] != nil } }
        return selection.flatMap { cards[$0] != nil ? [$0] : nil } ?? []
    }

    func select(_ item: String) {
        if !marked.contains(item) { marked = [] }
        selection = item
    }

    /// Shift- or ⌘-click: adds a card to the group, or takes it out.
    func toggle(_ item: String) {
        var group = selectedCards
        if let i = group.firstIndex(of: item) { group.remove(at: i) } else { group.append(item) }
        setGroup(group)
    }

    func setGroup(_ group: [String]) {
        marked = group.count > 1 ? group : []
        selection = group.last
        selectedFrame = nil; selectedLink = nil
    }

    func deselect() { marked = []; selection = nil; selectedFrame = nil; selectedLink = nil }
    func selectFrame(_ id: String) { deselect(); selectedFrame = id }

    func loadCanvases() {
        guard let ws = workspace else { return }
        boards = ws.boards()
        var times: [String: String] = [:]
        layouts = Dictionary(uniqueKeysWithValues: boards.map { board in
            let placed = ws.cards(on: board.id)
            for card in placed { times["\(board.id)/\(card.id)"] = card["updated"]?.stringValue }
            return (board.id, Dictionary(placed.compactMap { card in CardState(card).map { (card.id, $0) } }) { $1 })
        })
        touched = times
        frameLayouts = Dictionary(uniqueKeysWithValues: boards.map { board in
            (board.id, Dictionary(ws.frames(on: board.id).compactMap { f in FrameState(f).map { (f.id, $0) } }) { $1 })
        })
        links = Dictionary(ws.links().compactMap { l in LinkState(l).map { (l.id, $0) } }) { $1 }
        if !boards.contains(where: { $0.id == boardID }) { boardID = boards.first?.id }
        if selectedFrame.map({ frames[$0] == nil }) == true { selectedFrame = nil }
        if selectedLink.map({ links[$0] == nil }) == true { selectedLink = nil }
    }

    // MARK: canvases

    func newCanvas() {
        guard let ws = workspace else { return }
        let taken = Set(boards.map(\.title))
        let title = (1...).lazy.map { $0 == 1 ? "Untitled" : "Untitled \($0)" }.first { !taken.contains($0) }!
        let id = Self.newID("canvas")
        attempt { try ws.createBoard(id, title: title, by: .owner) }
        loadCanvases(); openCanvas(id); renaming = id; refreshActivity()
    }

    /// Finishes anything half typed and drops the selection of the canvas you're leaving.
    func openCanvas(_ id: String) {
        guard id != boardID else { return }
        saveNote(undo: nil); linkBox = nil; renamingFrame = nil
        deselect()
        boardID = id
    }

    func rename(_ id: String, to title: String) {
        renaming = nil
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let ws = workspace, let board = boards.first(where: { $0.id == id }), !clean.isEmpty, clean != board.title else { return }
        attempt { try ws.renameBoard(id, rev: board.rev, title: clean, by: .owner) }
        loadCanvases(); refreshActivity()
    }

    /// Only an empty canvas can be removed, so no arrangement is ever lost.
    func removeCanvas(_ id: String) {
        guard let ws = workspace, let board = boards.first(where: { $0.id == id }), canRemove(id) else { return }
        attempt { try ws.archiveBoard(id, rev: board.rev, by: .owner) }
        loadCanvases(); refreshActivity()
    }

    func canRemove(_ id: String) -> Bool { (layouts[id]?.isEmpty ?? true) && (frameLayouts[id]?.isEmpty ?? true) }

    static func newID(_ prefix: String) -> String { prefix + "-" + UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "").prefix(12) }

    // MARK: every change, and undo

    /// Every change on a canvas goes through here, so Edit ▸ Undo and Redo cover all of them.
    /// A refused change stops the rest, and whatever did happen can still be undone.
    @discardableResult
    func change(_ edits: [CanvasEdit], on board: String, name: String, undo: UndoManager?, quietly: Bool = false) -> Bool {
        guard let ws = workspace else { return false }
        let wanted = edits.filter(\.changesSomething).count
        var done: [CanvasEdit] = []
        for edit in edits where edit.changesSomething {
            if quietly { guard (try? ws.perform(edit, on: board, by: .owner)) != nil else { break } }
            else { guard attempt({ try ws.perform(edit, on: board, by: .owner) }) else { break } }
            done.append(edit)
        }
        readAgain(done.compactMap { if case .note(let id, _, _) = $0 { id } else { nil } })
        loadCanvases()
        if done.contains(where: { if case .link = $0 { true } else { false } }) { refreshGraph() }
        if let selection, library.all[selection]?.isArchived == true { deselect() }
        let all = done.count == wanted
        guard !done.isEmpty else { return all }
        if done.contains(where: { if case .card = $0 { false } else { true } }) { refreshActivity() }
        guard let undo else { return all }
        undo.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                model.saveNote(undo: nil); model.linkBox = nil
                model.boardID = board
                model.change(done.reversed().map(\.reversed), on: board, name: name, undo: undo)
            }
        }
        undo.setActionName(name)
        return all
    }

    // MARK: cards

    /// Puts something on the open canvas, at the free place nearest `point` (canvas points, top left of the card).
    func place(_ item: String, near point: CGPoint, exactly: Bool = false, undo: UndoManager?) {
        guard let board = boardID, cards[item] == nil else { return }
        let width = CardState.defaultWidth
        let spot = exactly ? point : CardState.freeSpot(near: point, width: width, avoiding: cards.map { rect($0.key, $0.value) })
        change([.card(item, from: nil, to: CardState(x: spot.x.rounded(), y: spot.y.rounded(), width: width))], on: board, name: "Place Card", undo: undo)
        select(item)
    }

    /// The middle of what's on screen, as the top left corner for a new card.
    var centreSpot: CGPoint {
        let middle = canvasView.canvas(CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2))
        return CGPoint(x: middle.x - CardState.defaultWidth / 2, y: middle.y - CardState.height(width: CardState.defaultWidth) / 2)
    }

    private func moved(_ state: CardState, by delta: CGSize) -> CardState {
        var to = state
        to.x = (state.x + delta.width).rounded(); to.y = (state.y + delta.height).rounded()
        return to
    }

    func move(_ items: [String], by delta: CGSize, undo: UndoManager?) {
        guard let board = boardID else { return }
        let edits = items.compactMap { id in cards[id].map { CanvasEdit.card(id, from: $0, to: moved($0, by: delta)) } }
        change(edits, on: board, name: edits.count > 1 ? "Move Cards" : "Move Card", undo: undo)
    }

    /// Takes what's selected off the canvas: cards, a frame (its cards stay) or a connection.
    /// The things themselves stay in Library; notes wait in the tray.
    func removeSelected(undo: UndoManager?) {
        guard let board = boardID else { return }
        if let id = selectedLink, let link = links[id] {
            change([.link(id, from: link, to: nil)], on: board, name: "Remove Connection", undo: undo)
        } else if let id = selectedFrame, let frame = frames[id] {
            change([.frame(id, from: frame, to: nil)], on: board, name: "Remove Frame", undo: undo)
        } else {
            let edits = selectedCards.compactMap { id in cards[id].map { CanvasEdit.card(id, from: $0, to: nil) } }
            change(edits, on: board, name: "Remove from Canvas", undo: undo)
            if edits.count > 1 { deselect() }
        }
    }

    func tidySelected(undo: UndoManager?) {
        guard let board = boardID, selectedCards.count > 1 else { return }
        let spots = CardState.tidied(selectedCards.compactMap { id in cards[id].map { (id, rect(id, $0)) } })
        change(selectedCards.compactMap { id in
            guard let from = cards[id], let spot = spots[id] else { return nil }
            var to = from; to.x = spot.x.rounded(); to.y = spot.y.rounded()
            return .card(id, from: from, to: to)
        }, on: board, name: "Tidy Selection", undo: undo)
    }

    /// What could still be put on this canvas, following the sidebar topic and Show Candidates like Library does.
    /// Notes that aren't on this canvas wait here too, since Library doesn't list them.
    var trayItems: [Record] {
        let notes = topic == nil ? library.all.values.filter { $0.type == .note && !$0.isArchived }.sorted { $0.id < $1.id } : []
        let all = library.decided(topic: topic) + notes + (showCandidates ? library.candidates(topic: topic) : [])
        return all.filter { cards[$0.id] == nil }
    }

    /// Lays a topic's decisions out in a block: centred on an empty canvas, otherwise below what's there.
    func addTopic(_ name: String, undo: UndoManager?) {
        guard let board = boardID else { return }
        let items = library.decided(topic: name).filter { cards[$0.id] == nil }
        guard !items.isEmpty else { return }
        let width = CardState.defaultWidth, gap = 28.0
        let columns = Int(Double(items.count).squareRoot().rounded(.up))
        let origin = contentBounds.map { CGPoint(x: $0.minX, y: $0.maxY + gap * 2) } ?? .zero
        change(items.enumerated().map { i, item in
            .card(item.id, from: nil, to: CardState(x: origin.x + Double(i % columns) * (width + gap),
                y: origin.y + Double(i / columns) * (CardState.height(width: width) + gap), width: width))
        }, on: board, name: "Add \(name)", undo: undo)
        zoomToFit()
    }

    // MARK: notes

    /// Starts a note at `point` (canvas points, its top left), or in the middle of the screen.
    func newNote(at point: CGPoint? = nil) {
        guard boardID != nil else { return }
        let spot = point ?? CardState.freeSpot(near: centreSpot, width: CardState.defaultWidth, avoiding: cards.map { rect($0.key, $0.value) })
        deselect(); linkBox = nil
        noteDraft = NoteDraft(id: Self.newID("note"), isNew: true, at: spot, text: "")
    }

    func editNote(_ id: String) {
        guard let state = cards[id], let record = library.all[id], record.type == .note else { return }
        select(id)
        let text = record["text"]?.stringValue ?? record.title
        noteDraft = NoteDraft(id: id, isNew: false, at: CGPoint(x: state.x, y: state.y), text: text, was: record["text"]?.stringValue ?? "")
    }

    /// Keeps what was typed. An empty new note is never created; emptying an old note leaves it as it was.
    func saveNote(undo: UndoManager?) {
        guard let draft = noteDraft, let board = boardID else { noteDraft = nil; return }
        noteDraft = nil
        let text = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if draft.isNew {
            change([.note(draft.id, from: nil, to: text),
                    .card(draft.id, from: nil, to: CardState(x: draft.at.x.rounded(), y: draft.at.y.rounded(), width: CardState.defaultWidth))],
                   on: board, name: "New Note", undo: undo)
            select(draft.id)
            return
        }
        guard text != draft.was.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        // Read the note from disk: a session may have changed it a moment ago.
        let onDisk = { () -> String? in
            guard let record = try? self.workspace?.item(draft.id), !record.isArchived else { return nil }
            return record["text"]?.stringValue ?? ""
        }
        if onDisk() == draft.was, change([.note(draft.id, from: draft.was, to: text)], on: board, name: "Edit Note", undo: undo, quietly: true) { return }
        let theirs = onDisk()
        if theirs != text { noteConflict = NoteConflict(id: draft.id, mine: text, theirs: theirs, who: lastSession(on: draft.id), at: draft.at) }
        reload()
    }

    // MARK: frames

    func groupInFrame(undo: UndoManager?) {
        guard let board = boardID, let frame = FrameState.around(selectedCards.compactMap { id in cards[id].map { rect(id, $0) } }, title: "Group") else { return }
        let id = Self.newID("frame")
        change([.frame(id, from: nil, to: frame)], on: board, name: "Group in a Frame", undo: undo)
        selectFrame(id); renamingFrame = id
    }

    /// The cards that move along when this frame moves.
    func cards(in frame: FrameState) -> [String] { cards.filter { frame.holds(rect($0.key, $0.value)) }.map(\.key).sorted() }

    func moveFrame(_ id: String, with held: [String], by delta: CGSize, undo: UndoManager?) {
        guard let board = boardID, let from = frames[id] else { return }
        var to = from; to.x = (from.x + delta.width).rounded(); to.y = (from.y + delta.height).rounded()
        let along = held.compactMap { card in cards[card].map { CanvasEdit.card(card, from: $0, to: moved($0, by: delta)) } }
        change([.frame(id, from: from, to: to)] + along, on: board, name: "Move Frame", undo: undo)
    }

    func resized(_ frame: FrameState, by delta: CGSize) -> FrameState {
        var to = frame
        to.width = max((frame.width + delta.width).rounded(), FrameState.smallest.width)
        to.height = max((frame.height + delta.height).rounded(), FrameState.smallest.height)
        return to
    }

    func resizeFrame(_ id: String, by delta: CGSize, undo: UndoManager?) {
        guard let board = boardID, let from = frames[id] else { return }
        change([.frame(id, from: from, to: resized(from, by: delta))], on: board, name: "Resize Frame", undo: undo)
    }

    func renameFrame(_ id: String, to title: String, was: String, undo: UndoManager?) {
        renamingFrame = nil
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let board = boardID, let from = frames[id], !clean.isEmpty, clean != was else { return }
        guard from.title == was else { errorMessage = "Someone else renamed that frame to \"\(from.title)\" while you were typing. Nothing was overwritten."; return }
        var to = from; to.title = clean
        change([.frame(id, from: from, to: to)], on: board, name: "Rename Frame", undo: undo)
    }

    func zoomToFrame(_ id: String) { if let frame = frames[id] { fit(frame.rect) } }

    // MARK: connections

    /// Opens the label box for a line between two things; if they're already connected, for that line.
    func connect(_ a: String, to b: String) {
        guard a != b, cards[a] != nil, cards[b] != nil else { return }
        saveNote(undo: nil)
        if let existing = linksHere.first(where: { Set([$0.link.from, $0.link.to]) == Set([a, b]) }) { editLink(existing.id) }
        else { linkBox = LinkBox(id: nil, from: a, to: b, label: "") }
    }

    func connectSelected() { if selectedCards.count == 2 { connect(selectedCards[0], to: selectedCards[1]) } }

    func editLink(_ id: String) {
        guard let link = links[id] else { return }
        deselect(); selectedLink = id
        linkBox = LinkBox(id: id, from: link.from, to: link.to, label: link.label, was: link)
    }

    func saveLink(label: String? = nil, undo: UndoManager?) {
        guard let box = linkBox, let board = boardID else { return }
        linkBox = nil
        let words = (label ?? box.label).trimmingCharacters(in: .whitespacesAndNewlines)
        let to = LinkState(from: box.from, to: box.to, label: words)
        // `was` is what you saw when you opened the box; the core refuses if it has changed since.
        if let id = box.id, let from = box.was { change([.link(id, from: from, to: to)], on: board, name: "Change Connection", undo: undo) }
        else if box.id == nil { change([.link(Self.newID("link"), from: nil, to: to)], on: board, name: "Connect", undo: undo) }
    }

    func removeLink(undo: UndoManager?) {
        guard let id = linkBox?.id else { linkBox = nil; return }
        linkBox = nil; selectedLink = id
        removeSelected(undo: undo)
    }

    /// Every connection a thing has, on any canvas: which way it points, its words, and the other end.
    func connections(of item: String) -> [(id: String, outgoing: Bool, label: String, other: Record)] {
        links.sorted { $0.key < $1.key }.compactMap { id, link in
            let outgoing = link.from == item
            guard outgoing || link.to == item, let other = library.all[outgoing ? link.to : link.from], !other.isArchived else { return nil }
            return (id, outgoing, link.label, other)
        }
    }

    // MARK: zoom

    var contentBounds: CGRect? {
        let all = cardsInOrder.map { rect($0.record.id, $0.state) } + frames.values.map(\.rect)
        return all.isEmpty ? nil : all.dropFirst().reduce(all[0]) { $0.union($1) }
    }

    func setCanvasView(_ view: CanvasView) { if inAround || inOutline { aroundOverride = view } else if inGraph { graphView = view; graphMoved = true } else if let boardID { canvasViews[boardID] = view } }

    /// Room is left at the top for the canvas names and at the bottom for the tray.
    private func fit(_ content: CGRect) {
        let room = CGSize(width: canvasSize.width, height: canvasSize.height - 100)
        setCanvasView(CanvasView.fitting(content, in: room, padding: 40).panned(by: CGSize(width: 0, height: 36)))
    }

    func zoomToFit() {
        guard canvasSize.width > 0 else { return }
        if inAround || inOutline { aroundOverride = nil; return }
        if inGraph { fitGraph(); return }
        guard let bounds = contentBounds else {
            setCanvasView(CanvasView(offset: CGSize(width: canvasSize.width / 2, height: canvasSize.height / 2))); return
        }
        fit(bounds)
    }

    func zoom(to value: Double, around anchor: CGPoint? = nil) {
        setCanvasView(canvasView.zoomed(to: value, around: anchor ?? CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)))
    }

    /// Opens Library with the same thing selected, wherever Library shows it.
    func showInLibrary(_ item: String) {
        guard library.all[item]?.type != .note else { return }
        saveNote(undo: nil); linkBox = nil
        marked = []; selection = item; kind = .library; sidebar = .everything; search = ""
        if library.decided().contains(where: { $0.id == item }) { mode = .topic; openRound = nil }
        else if let round = library.round(of: item) { mode = .date; openRound = round }
        else { mode = .topic; showCandidates = true; openRound = nil }
    }
}
