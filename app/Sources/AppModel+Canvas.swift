import BoardCore
import Foundation

/// One card going from one state to another. `nil` means it isn't on the canvas.
struct CardChange {
    let item: String
    let from: CardState?, to: CardState?
    var reversed: CardChange { CardChange(item: item, from: to, to: from) }
}

extension AppModel {
    var board: Record? { boards.first { $0.id == boardID } }
    var cards: [String: CardState] { boardID.flatMap { layouts[$0] } ?? [:] }
    var canvasView: CanvasView { boardID.flatMap { canvasViews[$0] } ?? CanvasView() }

    func canvases(showing item: String) -> [String] { boards.filter { layouts[$0.id]?[item] != nil }.map(\.title) }

    /// Cards from back to front: the last one put down is drawn last. Anything whose item is gone or put away isn't drawn.
    var cardsInOrder: [(record: Record, state: CardState)] {
        let board = boardID ?? ""
        return cards.compactMap { id, state in library.all[id].flatMap { $0.isArchived ? nil : ($0, state) } }
            .sorted { (touched["\(board)/\($0.0.id)"] ?? "", $0.0.id) < (touched["\(board)/\($1.0.id)"] ?? "", $1.0.id) }
    }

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
        if !boards.contains(where: { $0.id == boardID }) { boardID = boards.first?.id }
    }

    // MARK: canvases

    func newCanvas() {
        guard let ws = workspace else { return }
        let taken = Set(boards.map(\.title))
        let title = (1...).lazy.map { $0 == 1 ? "Untitled" : "Untitled \($0)" }.first { !taken.contains($0) }!
        let id = "canvas-" + UUID().uuidString.lowercased().prefix(8)
        attempt { try ws.createBoard(id, title: title, by: .owner) }
        loadCanvases(); boardID = id; renaming = id; refreshActivity()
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
        guard let ws = workspace, let board = boards.first(where: { $0.id == id }), layouts[id]?.isEmpty ?? true else { return }
        attempt { try ws.archiveBoard(id, rev: board.rev, by: .owner) }
        loadCanvases(); refreshActivity()
    }

    // MARK: cards

    /// Every change to cards goes through here, so Edit ▸ Undo and Redo cover all of them.
    func change(_ changes: [CardChange], on board: String, name: String, undo: UndoManager?) {
        guard let ws = workspace else { return }
        var done: [CardChange] = []
        for c in changes where c.from != c.to {
            if attempt({ try ws.setCard(c.item, on: board, from: c.from, to: c.to, by: .owner) }) {
                done.append(c)
                layouts[board, default: [:]][c.item] = c.to
                touched["\(board)/\(c.item)"] = Date().ISO8601Format(.iso8601.year().month().day().time(includingFractionalSeconds: true).timeZone(separator: .omitted))
            }
        }
        if done.count != changes.filter({ $0.from != $0.to }).count { loadCanvases() }
        guard !done.isEmpty, let undo else { return }
        undo.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                model.boardID = board
                model.change(done.reversed().map(\.reversed), on: board, name: name, undo: undo)
            }
        }
        undo.setActionName(name)
    }

    /// Puts something on the open canvas, at the free place nearest `point` (canvas points, top left of the card).
    func place(_ item: String, near point: CGPoint, exactly: Bool = false, undo: UndoManager?) {
        guard let board = boardID, cards[item] == nil else { return }
        let width = CardState.defaultWidth
        let spot = exactly ? point : CardState.freeSpot(near: point, width: width, avoiding: cards.values.map(\.frame))
        change([CardChange(item: item, from: nil, to: CardState(x: spot.x.rounded(), y: spot.y.rounded(), width: width))], on: board, name: "Place Card", undo: undo)
        selection = item
    }

    /// The middle of what's on screen, as the top left corner for a new card.
    var centreSpot: CGPoint {
        let middle = canvasView.canvas(CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2))
        return CGPoint(x: middle.x - CardState.defaultWidth / 2, y: middle.y - CardState.height(width: CardState.defaultWidth) / 2)
    }

    func move(_ item: String, by delta: CGSize, undo: UndoManager?) {
        guard let board = boardID, let from = cards[item] else { return }
        var to = from
        to.x = (from.x + delta.width).rounded(); to.y = (from.y + delta.height).rounded()
        change([CardChange(item: item, from: from, to: to)], on: board, name: "Move Card", undo: undo)
    }

    /// Takes the selected card off the canvas. The thing itself stays in Library.
    func removeSelectedCard(undo: UndoManager?) {
        guard let board = boardID, let item = selection, let from = cards[item] else { return }
        change([CardChange(item: item, from: from, to: nil)], on: board, name: "Remove from Canvas", undo: undo)
    }

    /// What could still be put on this canvas, following the sidebar topic and Show Candidates like Library does.
    var trayItems: [Record] {
        let all = library.decided(topic: topic) + (showCandidates ? library.candidates(topic: topic) : [])
        return all.filter { cards[$0.id] == nil }
    }

    /// Lays a topic's decisions out in a block: centred on an empty canvas, otherwise below what's there.
    func addTopic(_ name: String, undo: UndoManager?) {
        guard let board = boardID else { return }
        let items = library.decided(topic: name).filter { cards[$0.id] == nil }
        guard !items.isEmpty else { return }
        let width = CardState.defaultWidth, gap = 28.0
        let columns = Int(Double(items.count).squareRoot().rounded(.up))
        let bounds = contentBounds
        let origin = bounds.map { CGPoint(x: $0.minX, y: $0.maxY + gap * 2) } ?? CGPoint(x: 0, y: 0)
        change(items.enumerated().map { i, item in
            CardChange(item: item.id, from: nil, to: CardState(x: origin.x + Double(i % columns) * (width + gap),
                y: origin.y + Double(i / columns) * (CardState.height(width: width) + gap), width: width))
        }, on: board, name: "Add \(name)", undo: undo)
        zoomToFit()
    }

    // MARK: zoom

    var contentBounds: CGRect? {
        let frames = cardsInOrder.map(\.state.frame)
        return frames.isEmpty ? nil : frames.dropFirst().reduce(frames[0]) { $0.union($1) }
    }

    func setCanvasView(_ view: CanvasView) { if let boardID { canvasViews[boardID] = view } }

    /// Room is left at the top for the canvas names and at the bottom for the tray.
    func zoomToFit() {
        guard canvasSize.width > 0 else { return }
        guard let bounds = contentBounds else {
            setCanvasView(CanvasView(offset: CGSize(width: canvasSize.width / 2, height: canvasSize.height / 2))); return
        }
        let room = CGSize(width: canvasSize.width, height: canvasSize.height - 100)
        setCanvasView(CanvasView.fitting(bounds, in: room, padding: 40).panned(by: CGSize(width: 0, height: 36)))
    }

    func zoom(to value: Double, around anchor: CGPoint? = nil) {
        setCanvasView(canvasView.zoomed(to: value, around: anchor ?? CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)))
    }

    /// Opens Library with the same thing selected, wherever Library shows it.
    func showInLibrary(_ item: String) {
        selection = item; kind = .library; sidebar = .everything; search = ""
        if library.decided().contains(where: { $0.id == item }) { mode = .topic; openRound = nil }
        else if let round = library.round(of: item) { mode = .date; openRound = round }
        else { mode = .topic; showCandidates = true; openRound = nil }
    }
}
