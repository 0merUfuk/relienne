import CoreGraphics
import Foundation
import Testing
@testable import BoardCore

@Suite struct CanvasBoards {
    @Test func canvasesAreListedOldestFirstAndCanBeRenamedOrPutAway() throws {
        let f = try Fixture()
        let look = try f.ws.createBoard("look", title: "Look", by: .owner)
        let finale = try f.ws.createBoard("finale", title: "Finale", by: .owner)
        // Both saves can fall in the same millisecond. Ties are ordered by ID.
        let expected = look["created"] == finale["created"] ? ["Finale", "Look"] : ["Look", "Finale"]
        #expect(f.ws.boards().map(\.title) == expected)
        try f.ws.renameBoard("look", rev: 1, title: "Times of day", by: .owner)
        try f.ws.archiveBoard("finale", rev: 1, by: .owner)
        #expect(f.ws.boards().map(\.title) == ["Times of day"])
        #expect(throws: CoreError.self) { try f.ws.renameBoard("look", rev: 1, title: "Stale", by: .owner) }
    }

    @Test func severalUndoStepsOnTheSameCardWork() throws {
        let f = try Fixture()
        try f.ws.createBoard("look", title: "Look", by: .owner)
        let item = try f.ws.addItem(.note, title: "n", by: .owner)
        let a = CardState(x: 10, y: 20, width: 240), b = CardState(x: 300, y: 20, width: 240), c = CardState(x: 300, y: 400, width: 240)
        try f.ws.setCard(item.id, on: "look", from: nil, to: a, by: .owner)
        try f.ws.setCard(item.id, on: "look", from: a, to: b, by: .owner)
        try f.ws.setCard(item.id, on: "look", from: b, to: c, by: .owner)
        // undo, undo, undo, then redo
        try f.ws.setCard(item.id, on: "look", from: c, to: b, by: .owner)
        try f.ws.setCard(item.id, on: "look", from: b, to: a, by: .owner)
        try f.ws.setCard(item.id, on: "look", from: a, to: nil, by: .owner)
        #expect(f.ws.cards(on: "look").isEmpty)
        try f.ws.setCard(item.id, on: "look", from: nil, to: a, by: .owner)
        #expect(f.ws.cards(on: "look").compactMap(CardState.init) == [a])
        #expect(try f.ws.item(item.id) == item)          // the thing itself is never touched
        #expect(try f.errors.isEmpty)
    }

    @Test func aCardSomeoneElseMovedIsNotOverwritten() throws {
        let f = try Fixture()
        try f.ws.createBoard("look", title: "Look", by: .owner)
        let item = try f.ws.addItem(.note, title: "n", by: .owner)
        let a = CardState(x: 0, y: 0, width: 240), b = CardState(x: 50, y: 0, width: 240), theirs = CardState(x: 900, y: 900, width: 240)
        try f.ws.setCard(item.id, on: "look", from: nil, to: a, by: .owner)
        try f.ws.setCard(item.id, on: "look", from: a, to: theirs, by: .session("main"))
        #expect(throws: CoreError.self) { try f.ws.setCard(item.id, on: "look", from: a, to: b, by: .owner) }
        #expect(f.ws.cards(on: "look").compactMap(CardState.init) == [theirs])
    }
}

@Suite struct CanvasMath {
    @Test func fittingShowsEverythingAndNeverEnlargesPastFullSize() {
        let wide = CanvasView.fitting(CGRect(x: -500, y: 0, width: 2000, height: 600), in: CGSize(width: 900, height: 700), padding: 50)
        #expect(wide.zoom == 0.4)
        let r = wide.screen(CGRect(x: -500, y: 0, width: 2000, height: 600))
        #expect(abs(r.minX - 50) < 0.001); #expect(abs(r.midY - 350) < 0.001)
        let small = CanvasView.fitting(CGRect(x: 10, y: 10, width: 100, height: 80), in: CGSize(width: 900, height: 700), padding: 50)
        #expect(small.zoom == 1)
        #expect(small.screen(CGRect(x: 10, y: 10, width: 100, height: 80)).midX == 450)
    }
    @Test func zoomingKeepsThePointUnderThePointerStill() {
        let v = CanvasView(zoom: 1, offset: CGSize(width: 30, height: -40))
        let anchor = CGPoint(x: 400, y: 300)
        let before = v.canvas(anchor)
        let z = v.zoomed(to: 2, around: anchor)
        #expect(abs(z.canvas(anchor).x - before.x) < 0.001); #expect(abs(z.canvas(anchor).y - before.y) < 0.001)
        #expect(v.zoomed(to: 99, around: anchor).zoom == CanvasView.maxZoom)
        #expect(v.zoomed(to: 0.0001, around: anchor).zoom == CanvasView.minZoom)
    }
    @Test func newCardsNeverLandOnTopOfOthers() {
        var taken = [CardState(x: 0, y: 0, width: 240).frame]
        for _ in 0..<12 {
            let spot = CardState.freeSpot(near: CGPoint(x: 0, y: 0), width: 240, avoiding: taken)
            let frame = CardState(x: spot.x, y: spot.y, width: 240).frame
            #expect(!taken.contains { $0.intersects(frame) })
            taken.append(frame)
        }
    }

    @Test func cardsCanBeResizedRestackedAndCheckedCleanly() throws {
        let f = try Fixture()
        try f.ws.createBoard("wall", title: "Wall", by: .owner)
        let item = try f.ws.addItem(.note, title: "n", by: .owner)
        let initial = CardState(x: 10, y: 20, width: 240)
        let resized = CardState(x: 10, y: 20, width: 380, height: 220, z: 4)
        try f.ws.setCard(item.id, on: "wall", from: nil, to: initial, by: .owner)
        try f.ws.setCard(item.id, on: "wall", from: initial, to: resized, by: .owner)
        let stored = f.ws.cards(on: "wall").compactMap(CardState.init)
        #expect(stored == [resized])
        // Undo restores original width and clears optional height/z.
        try f.ws.setCard(item.id, on: "wall", from: resized, to: initial, by: .owner)
        #expect(f.ws.cards(on: "wall").compactMap(CardState.init) == [initial])
        #expect(try f.ws.check().isEmpty)
    }

    @Test func snapAndMasonryArrangeWithoutOverlap() {
        let moving = CGRect(x: 103, y: 204, width: 200, height: 150)
        let neighbor = CGRect(x: 100, y: 20, width: 180, height: 120)
        let snap = CanvasArrange.snap(moving: moving, to: [neighbor], threshold: 8)
        #expect(snap.origin.x == 100)
        #expect(snap.guides.contains { $0.axis == .vertical && $0.position == 100 })

        let packed = CanvasArrange.packMasonry([
            ("a", CGRect(x: 400, y: 400, width: 240, height: 120)),
            ("b", CGRect(x: 0, y: 10, width: 240, height: 240)),
            ("c", CGRect(x: 200, y: 50, width: 240, height: 160)),
            ("d", CGRect(x: 50, y: 300, width: 240, height: 180)),
        ], columns: 2, gap: 12)
        #expect(packed.count == 4)
        let rects = Array(packed.values)
        for i in rects.indices {
            for j in rects.indices where j > i {
                #expect(!rects[i].intersects(rects[j]))
            }
        }
    }

    @Test func heroBentoSeamlessMosaicAndClusterFramesWorkCleanly() throws {
        let hero = ("hero", CGRect(x: 0, y: 0, width: 160, height: 90), true)
        let s1 = ("s1", CGRect(x: 0, y: 0, width: 100, height: 100), false)
        let s2 = ("s2", CGRect(x: 0, y: 0, width: 100, height: 100), false)
        let s3 = ("s3", CGRect(x: 0, y: 0, width: 160, height: 90), false)
        let s4 = ("s4", CGRect(x: 0, y: 0, width: 160, height: 90), false)
        let bento = CanvasArrange.packHeroBento([hero, s1, s2, s3, s4], gap: 4, heroWidth: 420)
        #expect(bento.count == 5)
        #expect(bento["hero"]!.width == 420)
        #expect(bento["hero"]!.width > bento["s1"]!.width)

        let bentoRects = Array(bento.values)
        for i in bentoRects.indices {
            for j in bentoRects.indices where j > i {
                #expect(!bentoRects[i].intersects(bentoRects[j]))
            }
        }

        let mosaic = CanvasArrange.packSeamlessMosaic([
            ("a", CGRect(x: 0, y: 0, width: 200, height: 100)),
            ("b", CGRect(x: 0, y: 0, width: 100, height: 100)),
            ("c", CGRect(x: 0, y: 0, width: 100, height: 150)),
        ], targetWidth: 600, gap: 2, origin: .zero)
        #expect(mosaic.count == 3)
        #expect(mosaic.values.map(\.maxX).max() == 600)

        // Cluster frames with palette swatches + tinted placements survive write & `ws.check()`.
        let f = try Fixture()
        try f.ws.createBoard("wall", title: "Wall", by: .owner)
        let note = try f.ws.addItem(.note, title: "Lighting", by: .owner)
        let placed = CardState(x: 10, y: 20, width: 220, height: 90, z: 2, tint: NoteTint.amber.rawValue)
        let frame = FrameState(title: "Environment", x: 0, y: 0, width: 620, height: 420, style: "cluster", palette: ["#3A4A5A", "#D68D57"])
        try f.ws.perform(.card(note.id, from: nil, to: placed), on: "wall", by: .owner)
        try f.ws.perform(.frame("frame-env", from: nil, to: frame), on: "wall", by: .owner)
        let loadedCard = f.ws.cards(on: "wall").compactMap(CardState.init).first
        let loadedFrame = f.ws.frames(on: "wall").compactMap(FrameState.init).first
        #expect(loadedCard == placed)
        #expect(loadedFrame == frame)
        #expect(try f.ws.check().isEmpty)
    }
}
