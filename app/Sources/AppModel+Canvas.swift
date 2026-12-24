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

    /// Where a card sits on the canvas. Notes and text-only decisions stay compact; studio wall respects natural photo ratios.
    func rect(_ item: String, _ state: CardState) -> CGRect {
        if let h = state.height { return CGRect(x: state.x, y: state.y, width: state.width, height: h) }
        if let r = library.all[item] {
            if r.type == .note { return CGRect(x: state.x, y: state.y, width: state.width, height: CardState.noteHeight) }
            let pics = library.pictures(of: r)
            if pics.isEmpty { return CGRect(x: state.x, y: state.y, width: state.width, height: CanvasArrange.compactDecisionHeight) }
            if studioChrome, let first = pics.first, let thumb = workspace?.thumbnailURL(of: first),
               let ratio = ImageStore.shared.aspectRatio(of: thumb) {
                return CGRect(x: state.x, y: state.y, width: state.width, height: max(56, (state.width / ratio).rounded()))
            }
        }
        return state.frame
    }

    /// Cards from back to front: explicit z-order first, then last touched, then id.
    var cardsInOrder: [(record: Record, state: CardState)] {
        let board = boardID ?? ""
        return cards.compactMap { id, state in library.all[id].flatMap { $0.isArchived ? nil : ($0, state) } }
            .sorted {
                let (za, zb) = ($0.state.z ?? 0, $1.state.z ?? 0)
                if za != zb { return za < zb }
                return (touched["\(board)/\($0.0.id)"] ?? "", $0.0.id) < (touched["\(board)/\($1.0.id)"] ?? "", $1.0.id)
            }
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

    /// Puts something on the open canvas, respecting natural image aspect ratios or compact decision height.
    func place(_ item: String, near point: CGPoint, exactly: Bool = false, undo: UndoManager?) {
        guard let board = boardID, cards[item] == nil else { return }
        let width = CardState.defaultWidth
        let sample = CardState(x: 0, y: 0, width: width)
        let cardH = rect(item, sample).height
        let spot = exactly ? point : CardState.freeSpot(near: point, width: width, avoiding: cards.map { rect($0.key, $0.value) })
        let topZ = (cards.values.compactMap(\.z).max() ?? 0) + 1
        let explicitH: Double? = (library.all[item].map { !library.pictures(of: $0).isEmpty } ?? false) ? cardH : nil
        change([.card(item, from: nil, to: CardState(x: spot.x.rounded(), y: spot.y.rounded(), width: width, height: explicitH, z: topZ))],
               on: board, name: "Place Card", undo: undo)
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

    func resizeCard(_ id: String, to newSize: CGSize, undo: UndoManager?) {
        guard let board = boardID, let from = cards[id] else { return }
        var to = from
        to.width = max(CardState.minWidth, min(CardState.maxWidth, newSize.width.rounded()))
        to.height = max(48, newSize.height.rounded())
        change([.card(id, from: from, to: to)], on: board, name: "Resize Card", undo: undo)
    }

    func bringToFront(_ ids: [String], undo: UndoManager?) {
        guard let board = boardID, !ids.isEmpty else { return }
        var top = (cards.values.compactMap(\.z).max() ?? 0)
        let edits = ids.compactMap { id -> CanvasEdit? in
            guard let from = cards[id] else { return nil }
            top += 1
            var to = from; to.z = top
            return .card(id, from: from, to: to)
        }
        change(edits, on: board, name: "Bring to Front", undo: undo)
    }

    func sendToBack(_ ids: [String], undo: UndoManager?) {
        guard let board = boardID, !ids.isEmpty else { return }
        var bottom = (cards.values.compactMap(\.z).min() ?? 0)
        let edits = ids.reversed().compactMap { id -> CanvasEdit? in
            guard let from = cards[id] else { return nil }
            bottom -= 1
            var to = from; to.z = bottom
            return .card(id, from: from, to: to)
        }
        change(edits, on: board, name: "Send to Back", undo: undo)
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

    func packMasonry(_ ids: [String], columns: Int? = nil, inside frameID: String? = nil, undo: UndoManager?) {
        guard let board = boardID, ids.count > 1 else { return }
        let list = ids.compactMap { id in cards[id].map { (id: id, frame: rect(id, $0)) } }
        let frameOrigin = frameID.flatMap { frames[$0] }.map { CGPoint(x: $0.x + FrameState.padding, y: $0.y + FrameState.titleBand + FrameState.padding) }
        let packed = CanvasArrange.packMasonry(list, columns: columns, origin: frameOrigin)
        var edits: [CanvasEdit] = ids.compactMap { id in
            guard let from = cards[id], let target = packed[id] else { return nil }
            var to = from
            to.x = target.minX; to.y = target.minY; to.width = target.width; to.height = target.height
            return .card(id, from: from, to: to)
        }
        if let frameID, let oldFrame = frames[frameID], !packed.isEmpty,
           let updated = FrameState.around(Array(packed.values), title: oldFrame.title) {
            edits.append(.frame(frameID, from: oldFrame, to: updated))
        }
        change(edits, on: board, name: "Pack in Columns", undo: undo)
    }

    func packShelves(_ ids: [String], inside frameID: String? = nil, undo: UndoManager?) {
        guard let board = boardID, ids.count > 1 else { return }
        let list = ids.compactMap { id in cards[id].map { (id: id, frame: rect(id, $0)) } }
        let frameOrigin = frameID.flatMap { frames[$0] }.map { CGPoint(x: $0.x + FrameState.padding, y: $0.y + FrameState.titleBand + FrameState.padding) }
        let spots = CanvasArrange.packShelves(list, origin: frameOrigin)
        var edits: [CanvasEdit] = ids.compactMap { id in
            guard let from = cards[id], let pt = spots[id] else { return nil }
            var to = from; to.x = pt.x; to.y = pt.y
            return .card(id, from: from, to: to)
        }
        if let frameID, let oldFrame = frames[frameID] {
            let rects = ids.compactMap { id -> CGRect? in
                guard let s = cards[id], let pt = spots[id] else { return nil }
                return CGRect(origin: pt, size: rect(id, s).size)
            }
            if let updated = FrameState.around(rects, title: oldFrame.title) {
                edits.append(.frame(frameID, from: oldFrame, to: updated))
            }
        }
        change(edits, on: board, name: "Pack Tightly", undo: undo)
    }

    func alignSelected(_ mode: CanvasAlign, undo: UndoManager?) {
        guard let board = boardID, selectedCards.count > 1 else { return }
        let list = selectedCards.compactMap { id in cards[id].map { (id: id, frame: rect(id, $0)) } }
        let spots = CanvasArrange.align(list, mode: mode)
        change(selectedCards.compactMap { id in
            guard let from = cards[id], let pt = spots[id] else { return nil }
            var to = from; to.x = pt.x; to.y = pt.y
            return .card(id, from: from, to: to)
        }, on: board, name: mode.rawValue, undo: undo)
    }

    /// Populates a studio wall of floating topic clusters (`Hero Bento` layout + auto-extracted 5-color palettes
    /// + compact tinted sticky notes for locked direction rules), inspired by Milanote moodboards and Dribbble bento boards.
    func populateVisualWall(undo: UndoManager?) {
        guard let board = boardID else { return }
        var edits: [CanvasEdit] = []
        let startY = contentBounds.map { $0.maxY + 90 } ?? 0.0
        let colCount = 3, colGap = 84.0, rowGap = 64.0
        var colXOffsets = [0.0, 810.0, 1620.0]
        var colY = [Double](repeating: startY, count: colCount)
        var zOrder = (cards.values.compactMap(\.z).max() ?? 0) + 1

        for topic in library.topics() {
            let decided = library.decided(topic: topic.name)
            let decidedPics = decided.flatMap { r -> [Record] in
                let pics = library.pictures(of: r)
                return pics.isEmpty ? [] : pics
            }
            var seenIDs = Set<String>()
            var topicVisuals: [Record] = []
            for p in decidedPics where cards[p.id] == nil && seenIDs.insert(p.id).inserted { topicVisuals.append(p) }
            if topicVisuals.count < 7 {
                for g in library.grouped(library.pictureRecords.filter { ($0.topic ?? "Other") == topic.name && !Search.isTexture($0) })
                where cards[g.main.id] == nil && seenIDs.insert(g.main.id).inserted {
                    topicVisuals.append(g.main)
                    if topicVisuals.count >= 7 { break }
                }
            }
            guard !topicVisuals.isEmpty else { continue }

            // Shortest column keeps the overall Studio Wall wide, balanced, and free of empty vertical holes.
            let targetCol = colY.indices.min { colY[$0] < colY[$1] } ?? 0
            let colX = colXOffsets[targetCol]
            let rowY = colY[targetCol]

            // Put settled/locked art first so it becomes the large Hero focal piece.
            let ordered = topicVisuals.prefix(7).sorted { a, b in
                func rank(_ r: Record) -> Int { r.status == .locked ? 0 : r.status == .chosen ? 1 : 2 }
                return rank(a) != rank(b) ? rank(a) < rank(b) : a.id < b.id
            }

            let rawList: [(id: String, frame: CGRect, isHero: Bool)] = ordered.enumerated().map { idx, p in
                let ratio = workspace?.thumbnailURL(of: p).flatMap { ImageStore.shared.aspectRatio(of: $0) } ?? (16.0 / 9.0)
                return (p.id, CGRect(x: 0, y: 0, width: 220, height: max(60, (220.0 / ratio).rounded())), idx == 0)
            }
            let origin = CGPoint(x: colX + FrameState.padding, y: rowY + FrameState.clusterHeader + FrameState.padding)
            let packed = CanvasArrange.packHeroBento(rawList, gap: CanvasArrange.bentoGap, origin: origin, heroWidth: 440)
            var clusterRects = Array(packed.values)

            // Extract 5 dominant colors from the cluster's Hero / top art.
            let paletteHexes: [String] = ordered.first
                .flatMap { workspace?.thumbnailURL(of: $0) }
                .map { ImageStore.shared.palette(of: $0, count: 5) } ?? []

            // Tuck up to 2 compact tinted sticky decisions neatly beside/below the art cluster if text-only locked decisions exist.
            let textLocked = decided.filter { library.pictures(of: $0).isEmpty && $0.status == .locked && cards[$0.id] == nil }
            let bentoBounds = clusterRects.dropFirst().reduce(clusterRects[0]) { $0.union($1) }
            var stickyY = bentoBounds.maxY + 14
            var stickyX = bentoBounds.minX
            for (nIdx, d) in textLocked.prefix(2).enumerated() {
                let sw = min(290.0, (bentoBounds.width - 10) / 2.0)
                let sh = CanvasArrange.compactDecisionHeight
                let sr = CGRect(x: stickyX.rounded(), y: stickyY.rounded(), width: sw.rounded(), height: sh)
                edits.append(.card(d.id, from: nil, to: CardState(x: sr.minX, y: sr.minY, width: sr.width, height: sr.height, z: zOrder, tint: NoteTint.amber.rawValue)))
                clusterRects.append(sr)
                zOrder += 1
                stickyX += sw + 10
                if nIdx == 1 { stickyY += sh + 10 }
            }

            guard let frame = FrameState.around(clusterRects, title: topic.name, style: "cluster", palette: paletteHexes) else { continue }
            edits.append(.frame(Self.newID("frame"), from: nil, to: frame))
            for item in rawList {
                if let r = packed[item.id] {
                    edits.append(.card(item.id, from: nil, to: CardState(x: r.minX, y: r.minY, width: r.width, height: r.height, z: zOrder)))
                    zOrder += 1
                }
            }

            colY[targetCol] = frame.y + frame.height + rowGap
            if targetCol + 1 < colCount {
                colXOffsets[targetCol + 1] = max(colXOffsets[targetCol + 1], frame.x + frame.width + colGap)
            }
        }
        guard !edits.isEmpty else { return }
        change(edits, on: board, name: "Populate Art Direction Wall", undo: undo)
        zoomToFit()
    }

    /// PureRef-inspired edge-to-edge seamless visual wall (2px seams, zero outer boxes).
    func populatePureRefMosaic(undo: UndoManager?) {
        guard let board = boardID else { return }
        var seen = Set<String>()
        var picks: [Record] = []
        for r in library.decided() {
            for p in library.pictures(of: r) where cards[p.id] == nil && seen.insert(p.id).inserted { picks.append(p) }
        }
        if picks.count < 24 {
            for g in library.grouped(library.pictureRecords.filter { !Search.isTexture($0) }) where cards[g.main.id] == nil && seen.insert(g.main.id).inserted {
                picks.append(g.main)
                if picks.count >= 36 { break }
            }
        }
        let subset = Array(picks.prefix(36))
        guard !subset.isEmpty else { return }
        let startY = contentBounds.map { $0.maxY + 80 } ?? 0.0
        let rawList: [(id: String, frame: CGRect)] = subset.map { p in
            let ratio = workspace?.thumbnailURL(of: p).flatMap { ImageStore.shared.aspectRatio(of: $0) } ?? (16.0 / 9.0)
            return (p.id, CGRect(x: 0, y: 0, width: 240, height: max(64, (240.0 / ratio).rounded())))
        }
        let packed = CanvasArrange.packSeamlessMosaic(rawList, targetWidth: 1960, gap: 2, origin: CGPoint(x: 0, y: startY), idealRowHeight: 235)
        var zOrder = (cards.values.compactMap(\.z).max() ?? 0) + 1
        let edits: [CanvasEdit] = subset.compactMap { p in
            guard let r = packed[p.id] else { return nil }
            defer { zOrder += 1 }
            return .card(p.id, from: nil, to: CardState(x: r.minX, y: r.minY, width: r.width, height: r.height, z: zOrder))
        }
        guard !edits.isEmpty else { return }
        change(edits, on: board, name: "Populate PureRef Wall", undo: undo)
        zoomToFit()
    }

    func packHeroBento(_ ids: [String], inside frameID: String? = nil, undo: UndoManager?) {
        guard let board = boardID, ids.count > 1 else { return }
        let lib = library
        let widths = Dictionary(uniqueKeysWithValues: ids.compactMap { id in cards[id].map { (id, rect(id, $0).width) } })
        func rank(_ id: String) -> Int {
            let s = lib.all[id]?.status
            return s == .locked ? 0 : s == .chosen ? 1 : 2
        }
        let ordered = ids.sorted { a, b in
            let (ra, rb) = (rank(a), rank(b))
            if ra != rb { return ra < rb }
            let (wa, wb) = (widths[a] ?? 0, widths[b] ?? 0)
            return wa != wb ? wa > wb : a < b
        }
        let list = ordered.enumerated().compactMap { idx, id in cards[id].map { (id: id, frame: rect(id, $0), isHero: idx == 0) } }
        let topPad = frameID.flatMap { frames[$0] }.map { $0.isCluster ? FrameState.clusterHeader : FrameState.titleBand } ?? FrameState.titleBand
        let origin = frameID.flatMap { frames[$0] }.map { CGPoint(x: $0.x + FrameState.padding, y: $0.y + topPad + FrameState.padding) }
            ?? CGPoint(x: list.map(\.frame.minX).min()!, y: list.map(\.frame.minY).min()!)
        let packed = CanvasArrange.packHeroBento(list, gap: CanvasArrange.bentoGap, origin: origin)
        applyPackedRects(packed, inside: frameID, on: board, name: "Pack Hero Bento", undo: undo)
    }

    func packSeamless(_ ids: [String], inside frameID: String? = nil, undo: UndoManager?) {
        guard let board = boardID, ids.count > 1 else { return }
        let list = ids.compactMap { id in cards[id].map { (id: id, frame: rect(id, $0)) } }
        let topPad = frameID.flatMap { frames[$0] }.map { $0.isCluster ? FrameState.clusterHeader : FrameState.titleBand } ?? FrameState.titleBand
        let origin = frameID.flatMap { frames[$0] }.map { CGPoint(x: $0.x + FrameState.padding, y: $0.y + topPad + FrameState.padding) }
            ?? CGPoint(x: list.map(\.frame.minX).min()!, y: list.map(\.frame.minY).min()!)
        let span = max(720, min(1240, Double(list.count) * 160))
        let packed = CanvasArrange.packSeamlessMosaic(list, targetWidth: span, gap: 2, origin: origin)
        applyPackedRects(packed, inside: frameID, on: board, name: "Pack Seamless Mosaic", undo: undo)
    }

    private func applyPackedRects(_ packed: [String: CGRect], inside frameID: String?, on board: String, name: String, undo: UndoManager?) {
        var edits: [CanvasEdit] = packed.keys.sorted().compactMap { id in
            guard let from = cards[id], let target = packed[id] else { return nil }
            var to = from
            to.x = target.minX; to.y = target.minY; to.width = target.width; to.height = target.height
            return .card(id, from: from, to: to)
        }
        if let frameID, let oldFrame = frames[frameID], !packed.isEmpty,
           let updated = FrameState.around(Array(packed.values), title: oldFrame.title, style: oldFrame.style, palette: oldFrame.palette) {
            edits.append(.frame(frameID, from: oldFrame, to: updated))
        }
        change(edits, on: board, name: name, undo: undo)
    }

    func setFrameStyle(_ id: String, style: String?, undo: UndoManager?) {
        guard let board = boardID, let from = frames[id] else { return }
        var to = from
        to.style = style
        change([.frame(id, from: from, to: to)], on: board, name: style == "cluster" ? "Make Floating Cluster" : "Show Frame Box", undo: undo)
    }

    func extractPalette(forFrame id: String, undo: UndoManager?) {
        guard let board = boardID, let from = frames[id] else { return }
        let held = cards(in: from)
        let firstThumb = held.compactMap { cid -> URL? in
            guard let r = library.all[cid], let pic = library.pictures(of: r).first else { return nil }
            return workspace?.thumbnailURL(of: pic)
        }.first
        guard let firstThumb else { return }
        let hexes = ImageStore.shared.palette(of: firstThumb, count: 5)
        guard !hexes.isEmpty else { return }
        var to = from
        to.palette = hexes
        to.style = "cluster"
        change([.frame(id, from: from, to: to)], on: board, name: "Extract Palette", undo: undo)
    }

    func setCardTint(_ ids: [String], tint: NoteTint?, undo: UndoManager?) {
        guard let board = boardID, !ids.isEmpty else { return }
        let edits = ids.compactMap { id -> CanvasEdit? in
            guard let from = cards[id] else { return nil }
            var to = from
            to.tint = tint == .warm ? nil : tint?.rawValue
            return .card(id, from: from, to: to)
        }
        change(edits, on: board, name: "Change Note Color", undo: undo)
    }

    func toggleCanvasFocus() { setCanvasFocus(!canvasFocus) }

    func setCanvasFocus(_ on: Bool) {
        guard canvasFocus != on else { return }
        if on {
            inspectorBeforeFocus = showInspector
            canvasFocus = true
            showInspector = false
        } else {
            canvasFocus = false
            showInspector = inspectorBeforeFocus
        }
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
