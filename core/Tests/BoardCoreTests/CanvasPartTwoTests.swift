import CoreGraphics
import Foundation
import Testing
@testable import BoardCore

@Suite struct CanvasEdits {
    func setUp() throws -> (Fixture, String, String) {
        let f = try Fixture()
        try f.ws.createBoard("look", title: "Look", by: .owner)
        let a = try f.ws.addItem(.decision, title: "Backdrop", by: .owner)
        let b = try f.ws.addItem(.decision, title: "Sunset light", by: .owner)
        return (f, a.id, b.id)
    }
    /// Does the edits, then undoes them newest first, then redoes them.
    func roundTrip(_ f: Fixture, _ edits: [CanvasEdit], check: (String) throws -> Void) throws {
        for e in edits { try f.ws.perform(e, on: "look", by: .owner) }; try check("done")
        for e in edits.reversed() { try f.ws.perform(e.reversed, on: "look", by: .owner) }; try check("undone")
        for e in edits { try f.ws.perform(e, on: "look", by: .owner) }; try check("redone")
        #expect(try f.errors.isEmpty)
    }

    @Test func aNoteCanBeWrittenPlacedChangedAndTakenBack() throws {
        let (f, _, _) = try setUp()
        let spot = CardState(x: 5, y: 6, width: 240)
        try roundTrip(f, [.note("note-1", from: nil, to: "The day passes as you climb.\nFinale at sunset."),
                          .card("note-1", from: nil, to: spot),
                          .note("note-1", from: "The day passes as you climb.\nFinale at sunset.", to: "Finale at sunset.")]) { stage in
            let notes = try f.ws.find(Query(type: .note))
            if stage == "undone" { #expect(notes.isEmpty); #expect(f.ws.cards(on: "look").isEmpty) }
            else { #expect(notes.map(\.title) == ["Finale at sunset."]); #expect(notes.first?["text"]?.stringValue == "Finale at sunset.") }
        }
    }
    @Test func aNoteTitleIsItsFirstLineCutShort() {
        #expect(CanvasEdit.noteTitle("  First line  \nsecond") == "First line")
        #expect(CanvasEdit.noteTitle(String(repeating: "x", count: 200)).count == 60)
    }
    @Test func framesCanBeMadeMovedRenamedAndRemoved() throws {
        let (f, _, _) = try setUp()
        let made = FrameState(title: "Times of day", x: 0, y: 0, width: 500, height: 300)
        var moved = made; moved.x = 40; moved.title = "Light"
        try roundTrip(f, [.frame("frame-1", from: nil, to: made), .frame("frame-1", from: made, to: moved)]) { stage in
            #expect(f.ws.frames(on: "look").compactMap(FrameState.init) == (stage == "undone" ? [] : [moved]))
        }
        try f.ws.perform(.frame("frame-1", from: moved, to: nil), on: "look", by: .owner)
        #expect(f.ws.frames(on: "look").isEmpty)
    }
    @Test func connectionsCanBeMadeRelabelledAndRemoved() throws {
        let (f, a, b) = try setUp()
        let made = LinkState(from: a, to: b, label: "built from"), renamed = LinkState(from: a, to: b, label: "lights")
        try roundTrip(f, [.link("link-1", from: nil, to: made), .link("link-1", from: made, to: renamed)]) { stage in
            #expect(f.ws.links().compactMap(LinkState.init) == (stage == "undone" ? [] : [renamed]))
        }
        try f.ws.perform(.link("link-1", from: renamed, to: nil), on: "look", by: .owner)
        #expect(f.ws.links().isEmpty)
        #expect(try f.ws.item(a).rev == 1)              // the things themselves are never touched
    }
    @Test func aConnectionNeedsTwoDifferentExistingThings() throws {
        let (f, a, _) = try setUp()
        #expect(throws: CoreError.self) { try f.ws.perform(.link("l", from: nil, to: LinkState(from: a, to: a, label: "")), on: "look", by: .owner) }
        #expect(throws: CoreError.self) { try f.ws.perform(.link("l", from: nil, to: LinkState(from: a, to: "nothing", label: "")), on: "look", by: .owner) }
        #expect(f.ws.links().isEmpty)
    }
    @Test func nothingSomeoneElseChangedIsOverwritten() throws {
        let (f, a, b) = try setUp()
        let session = Actor.session("main")
        let frame = FrameState(title: "A", x: 0, y: 0, width: 100, height: 100)
        let link = LinkState(from: a, to: b, label: "one")
        try f.ws.perform(.frame("fr", from: nil, to: frame), on: "look", by: .owner)
        try f.ws.perform(.link("li", from: nil, to: link), on: "look", by: .owner)
        try f.ws.perform(.note("no", from: nil, to: "mine"), on: "look", by: .owner)
        try f.ws.perform(.frame("fr", from: frame, to: FrameState(title: "theirs", x: 0, y: 0, width: 100, height: 100)), on: "look", by: session)
        try f.ws.perform(.link("li", from: link, to: LinkState(from: a, to: b, label: "theirs")), on: "look", by: session)
        try f.ws.perform(.note("no", from: "mine", to: "theirs"), on: "look", by: session)
        #expect(throws: CoreError.self) { try f.ws.perform(.frame("fr", from: frame, to: nil), on: "look", by: .owner) }
        #expect(throws: CoreError.self) { try f.ws.perform(.link("li", from: link, to: nil), on: "look", by: .owner) }
        #expect(throws: CoreError.self) { try f.ws.perform(.note("no", from: "mine", to: nil), on: "look", by: .owner) }
        #expect(f.ws.frames(on: "look").map(\.title) == ["theirs"])
        #expect(f.ws.links().compactMap(LinkState.init).map(\.label) == ["theirs"])
        #expect(try f.ws.item("no")["text"]?.stringValue == "theirs")
    }
    @Test func aNoteEditCannotTouchSomethingThatIsNotANote() throws {
        let (f, a, _) = try setUp()
        #expect(throws: CoreError.self) { try f.ws.perform(.note(a, from: nil, to: "text"), on: "look", by: .owner) }
        #expect(throws: CoreError.self) { try f.ws.perform(.note(a, from: "Backdrop", to: nil), on: "look", by: .owner) }
        #expect(try f.ws.item(a).title == "Backdrop")
    }
}

@Suite struct CanvasShapes {
    @Test func aFrameWrapsItsCardsWithRoomForItsName() {
        let frame = FrameState.around([CGRect(x: 100, y: 100, width: 240, height: 180), CGRect(x: 400, y: 150, width: 240, height: 180)], title: "G")!
        #expect(frame.x < 100); #expect(frame.y < 100 - FrameState.titleBand + 1)
        #expect(frame.rect.contains(CGRect(x: 100, y: 100, width: 540, height: 230)))
        #expect(frame.holds(CGRect(x: 100, y: 100, width: 240, height: 180)))
        #expect(!frame.holds(CGRect(x: 900, y: 100, width: 240, height: 180)))
        #expect(FrameState.around([], title: "none") == nil)
    }
    @Test func aLineLeavesTheSidesThatFaceEachOther() {
        let left = CGRect(x: 0, y: 0, width: 100, height: 80), right = CGRect(x: 300, y: 10, width: 100, height: 80), below = CGRect(x: 10, y: 400, width: 100, height: 80)
        let across = LinkRoute(from: left, to: right)
        #expect(across.start == CGPoint(x: 100, y: 40)); #expect(across.end == CGPoint(x: 300, y: 50))
        #expect(across.middle == CGPoint(x: 200, y: 45))
        let down = LinkRoute(from: left, to: below)
        #expect(down.start == CGPoint(x: 50, y: 80)); #expect(down.end == CGPoint(x: 60, y: 400))
        let back = LinkRoute(from: right, to: left)
        #expect(back.start == across.end); #expect(back.end == across.start)
    }
    @Test func tidyingLinesCardsUpWithoutOverlapping() {
        let messy: [(String, CGRect)] = [("a", CGRect(x: 500, y: 40, width: 240, height: 183)), ("b", CGRect(x: 20, y: 45, width: 240, height: 183)),
                                         ("c", CGRect(x: 60, y: 90, width: 240, height: 104)), ("d", CGRect(x: 10, y: 600, width: 240, height: 183))]
        let spots = CardState.tidied(messy)
        let frames = messy.map { CGRect(origin: spots[$0.0]!, size: $0.1.size) }
        for i in frames.indices { for j in frames.indices where i < j { #expect(!frames[i].intersects(frames[j])) } }
        #expect(frames.map(\.minX).min() == 10); #expect(frames.map(\.minY).min() == 40)
        // Read row by row, they stay in the order you saw them: b, c and a share the top row; d is below.
        #expect(spots.sorted { ($0.value.y, $0.value.x) < ($1.value.y, $1.value.x) }.map(\.key) == ["b", "c", "a", "d"])
    }
}
