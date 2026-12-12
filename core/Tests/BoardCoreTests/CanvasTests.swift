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
}
