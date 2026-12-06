import Foundation
import Testing
@testable import BoardCore

@Suite struct BoardWeb {
    func record(_ id: String, _ type: String, status: String? = nil, topic: String? = nil, extra: Fields = [:]) -> Record {
        var f: Fields = ["id": .string(id), "type": .string(type), "title": .string(id)]
        if let status { f["status"] = .string(status) }
        if let topic { f["topic"] = .string(topic) }
        f.merge(extra) { $1 }
        return Record(f)
    }
    func link(_ id: String, _ from: String, _ to: String, _ label: String) -> Record {
        Record(["id": .string(id), "from": .string(from), "to": .string(to), "label": .string(label)])
    }
    func edges(_ g: BoardGraph, _ k: BoardGraph.EdgeKind) -> [String] { g.edges.filter { $0.kind == k }.map { "\($0.from)>\($0.to)" } }

    @Test func roundsPicturesDecisionsAndTopicsJoinUp() {
        let g = BoardGraph(items: [
            record("iter-09", "iteration", extra: ["art": ["art-a"]]), record("iter-10", "iteration", extra: ["art": ["art-b"]]),
            record("art-a", "art", status: "chosen", topic: "Tower", extra: ["iteration": "iter-09"]),
            record("art-b", "art", status: "candidate", extra: ["iteration": "iter-10"]),
            record("d1", "decision", status: "locked", topic: "Tower", extra: ["art": ["art-a"]]),
            record("d2", "decision", status: "chosen", topic: "Platform")], links: [])
        // Round 10 comes after round 9, not before it as plain text order would say.
        #expect(edges(g, .nextRound) == ["iter-09>iter-10"])
        // The same fact from the picture and from the round makes one line.
        #expect(edges(g, .madeIn) == ["iter-09>art-a", "iter-10>art-b"])
        #expect(edges(g, .decided) == ["d1>art-a"])
        #expect(edges(g, .topic) == ["topic:Platform>d2", "topic:Tower>d1"])
        let s = g.summary
        #expect(s.pictures == 2 && s.rounds == 2 && s.decisions == 2 && s.topics == 2)
        #expect(s.decisionsWithPictures == 1 && s.picturesInDecisions == 1)
    }
    @Test func putAwayThingsAndLinesToThemAreLeftOut() {
        let g = BoardGraph(items: [
            record("iter-01", "iteration"), record("art-a", "art", extra: ["iteration": "iter-01"]),
            record("art-gone", "art", extra: ["iteration": "iter-01", "archived": true]),
            record("d", "decision", topic: "Tower", extra: ["art": ["art-a", "art-gone", "art-missing"]])],
            links: [link("l1", "art-a", "art-gone", "then")])
        #expect(g.node("art-gone") == nil)
        #expect(edges(g, .decided) == ["d>art-a"])
        #expect(g.edges.filter { $0.kind == .drawn }.isEmpty)
    }
    @Test func storedConnectionsKeepTheirWordsAndReplacesIsItsOwnKind() {
        let g = BoardGraph(items: [record("art-a", "art"), record("art-b", "art"), record("note-1", "note"), record("note-2", "note")],
            links: [link("l1", "art-a", "art-b", "same light"), link("l2", "art-b", "art-a", "replaces"), link("l3", "art-a", "note-1", ""),
                    link("l4", "art-a", "art-nowhere", "x"), link("l5", "art-a", "art-a", "self")])
        #expect(g.edges.filter { $0.kind == .drawn }.map(\.label).sorted() == ["", "same light"])
        #expect(edges(g, .replaces) == ["art-b>art-a"])
        // A note appears only when a line reaches it; unrelated notes don't clutter the web.
        #expect(g.node("note-1")?.kind == .note && g.node("note-2") == nil)
        #expect(g.edges.allSatisfy { $0.linkID != nil || $0.kind != .drawn })
        #expect(g.summary.edges[.drawn] == 2 && g.summary.edges[.replaces] == 1)
    }
    @Test func neighboursListEveryLineOnTheThing() {
        let g = BoardGraph(items: [
            record("iter-01", "iteration", extra: ["art": ["art-a", "art-b"]]), record("iter-02", "iteration"),
            record("art-a", "art", extra: ["iteration": "iter-01"]), record("art-b", "art", extra: ["iteration": "iter-01"])], links: [])
        let near = g.neighbours(of: "iter-01")
        #expect(Set(near.map(\.node.id)) == ["art-a", "art-b", "iter-02"])
        #expect(g.neighbours(of: "art-a").map(\.node.id) == ["iter-01"])
        #expect(g.neighbours(of: "nothing").isEmpty)
    }
    @Test func theSameBoardAlwaysGivesTheSameWeb() {
        let items = (0..<30).map { record("art-\($0)", "art", extra: ["iteration": .string("iter-\($0 % 3)")]) } + (0..<3).map { record("iter-\($0)", "iteration") }
        let a = BoardGraph(items: items, links: []), b = BoardGraph(items: items.reversed(), links: [])
        #expect(a.nodes == b.nodes && a.edges == b.edges)
    }
    @Test func aRealBoardGivesTheSameWebAsItsStoredFacts() throws {
        let f = try Fixture()
        let one = try f.ws.addArt(try f.picture("a.png", shade: 0.2), iteration: "iter-01", by: main)
        let two = try f.ws.addArt(try f.picture("b.png", shade: 0.6), iteration: "iter-01", by: main)
        _ = try f.ws.addItem(.iteration, title: "Round 1", id: "iter-01", fields: ["art": [.string(one.id), .string(two.id)]], by: main)
        let d = try f.ws.addItem(.decision, title: "Pick a", fields: ["art": [.string(one.id)], "topic": "Tower"], by: .owner)
        let replaced = try f.ws.replace(two.id, rev: 1, with: one.id)
        let g = try f.ws.graph()
        #expect(edges(g, .madeIn).count == 2 && edges(g, .decided) == ["\(d.id)>\(one.id)"])
        #expect(edges(g, .replaces) == ["\(one.id)>\(two.id)"])
        #expect(g.edges.first { $0.kind == .replaces }?.linkID == replaced.link.id)
        #expect(g.node(two.id)?.status == .superseded)
    }
}

@Suite struct BoardWebLayout {
    func board(rounds: Int, perRound: Int) -> BoardGraph {
        var items: [Record] = []
        for r in 0..<rounds {
            let ids = (0..<perRound).map { "art-\(r)-\($0)" }
            items.append(Record(["id": .string("iter-\(r)"), "type": "iteration", "title": .string("R\(r)"), "art": .array(ids.map { .string($0) })]))
            for id in ids { items.append(Record(["id": .string(id), "type": "art", "title": .string(id), "iteration": .string("iter-\(r)")])) }
        }
        items.append(Record(["id": "d1", "type": "decision", "title": "d1", "topic": "Tower", "art": ["art-0-0", "art-1-0"]]))
        return BoardGraph(items: items, links: [])
    }
    @Test func everyDotGetsAPlaceAndTheSameBoardGivesTheSamePicture() {
        let g = board(rounds: 6, perRound: 8)
        let a = GraphLayout.compute(g), b = GraphLayout.compute(g)
        #expect(a.count == g.nodes.count)
        #expect(a == b)
        #expect(a.values.allSatisfy { $0.x.isFinite && $0.y.isFinite })
    }
    @Test func dotsOfOneRoundSitCloserTogetherThanDotsOfDifferentRounds() {
        let g = board(rounds: 6, perRound: 8)
        let p = GraphLayout.compute(g)
        func dist(_ a: String, _ b: String) -> Double { hypot(Double(p[a]!.x - p[b]!.x), Double(p[a]!.y - p[b]!.y)) }
        let same = (1..<8).map { dist("art-2-0", "art-2-\($0)") }.reduce(0, +) / 7
        let other = (0..<8).map { dist("art-2-0", "art-4-\($0)") }.reduce(0, +) / 8
        #expect(same < other)
    }
    @Test func aSmallChangeKeepsTheOldDotsWhereTheyWere() {
        let g = board(rounds: 6, perRound: 8)
        let first = GraphLayout.compute(g)
        var items = (0..<6).flatMap { r -> [Record] in
            let ids = (0..<8).map { "art-\(r)-\($0)" }
            return [Record(["id": .string("iter-\(r)"), "type": "iteration", "title": "x", "art": .array(ids.map { .string($0) })])]
                + ids.map { Record(["id": .string($0), "type": "art", "title": "x", "iteration": .string("iter-\(r)")]) }
        }
        items.append(Record(["id": "d1", "type": "decision", "title": "d1", "topic": "Tower", "art": ["art-0-0", "art-1-0"]]))
        items.append(Record(["id": "art-new", "type": "art", "title": "new", "iteration": "iter-3"]))
        let second = GraphLayout.compute(BoardGraph(items: items, links: []), previous: first)
        let moved = first.map { hypot(Double($0.value.x - second[$0.key]!.x), Double($0.value.y - second[$0.key]!.y)) }
        #expect(moved.max()! < 60)
        let near = hypot(Double(second["art-new"]!.x - second["iter-3"]!.x), Double(second["art-new"]!.y - second["iter-3"]!.y))
        #expect(near < 80)
    }
    @Test func aRealSizedBoardIsFastEnoughToLayOut() {
        let g = board(rounds: 80, perRound: 7)
        let start = Date()
        let p = GraphLayout.compute(g)
        let seconds = Date().timeIntervalSince(start)
        print("layout of \(g.nodes.count) dots took \(seconds) s (debug build)")
        #expect(p.count == g.nodes.count)
        #expect(seconds < 20)
    }
    @Test func fitShowsTheWholePictureInTheWindow() {
        let b = CGRect(x: -900, y: -500, width: 1800, height: 1000)
        let v = GraphLayout.fit(b, in: CGSize(width: 900, height: 600))
        let corner = v.screen(CGPoint(x: b.minX, y: b.minY)), far = v.screen(CGPoint(x: b.maxX, y: b.maxY))
        #expect(corner.x >= 0 && corner.y >= 0 && far.x <= 900 && far.y <= 600)
    }
}

@Suite struct BoardAround {
    func rec(_ id: String, _ type: String, status: String? = nil, topic: String? = nil, extra: Fields = [:]) -> Record {
        var f: Fields = ["id": .string(id), "type": .string(type), "title": .string(id)]
        if let status { f["status"] = .string(status) }
        if let topic { f["topic"] = .string(topic) }
        f.merge(extra) { $1 }
        return Record(f)
    }
    /// One round of `n` pictures; the first is locked and belongs to a Tower decision.
    func board(_ n: Int) -> BoardGraph {
        var items = [rec("iter-01", "iteration"), rec("d1", "decision", status: "locked", topic: "Tower", extra: ["art": ["art-00"]])]
        for i in 0..<n {
            let id = String(format: "art-%02d", i)
            items.append(rec(id, "art", status: i == 0 ? "locked" : i == 1 ? "chosen" : "candidate", extra: ["iteration": "iter-01"]))
        }
        return BoardGraph(items: items, links: [])
    }

    @Test func aPictureSitsInTheMiddleWithItsRoundAndDecisionAround() throws {
        let a = try #require(AroundLayout.compute(board(12), centre: "art-00", width: 800, height: 700))
        #expect(a.centre == "art-00" && a.spot("art-00")?.ring == 0)
        #expect(a.spot("art-00")?.x == 400 && a.spot("art-00")?.y == 350)
        #expect(a.spot("iter-01")?.ring == 1 && a.spot("d1")?.ring == 1)
        // The round's other pictures show in the outer ring, the middle one is not repeated.
        #expect(a.spots.filter { $0.ring == 2 }.count == 7)
        #expect(Set(a.spots.map(\.id)).count == a.spots.count)
    }
    @Test func aBigRoundShowsLockedAndChosenFirstAndSaysHowManyAreLeftOut() throws {
        let a = try #require(AroundLayout.compute(board(60), centre: "iter-01", width: 800, height: 700))
        #expect(a.spots.filter { $0.ring == 1 && $0.id.hasPrefix("art") }.count == 30)
        #expect(a.hidden == 30)
        #expect(a.spot("art-00") != nil && a.spot("art-01") != nil)
        #expect(a.edges.allSatisfy { a.spot($0.from) != nil && a.spot($0.to) != nil })
    }
    @Test func everythingStaysInsideTheWindowAndTheSameInputGivesTheSameArrangement() throws {
        let g = board(40)
        let a = try #require(AroundLayout.compute(g, centre: "d1", width: 900, height: 600))
        for s in a.spots { #expect(s.x >= 0 && s.x <= 900 && s.y >= 0 && s.y <= 600) }
        #expect(a.spots == AroundLayout.compute(g, centre: "d1", width: 900, height: 600)?.spots)
        #expect(AroundLayout.compute(g, centre: "nothing", width: 900, height: 600) == nil)
    }
}

@Suite struct BoardOutline {
    func rec(_ id: String, _ type: String, status: String? = nil, topic: String? = nil, extra: Fields = [:]) -> Record {
        var f: Fields = ["id": .string(id), "type": .string(type), "title": .string(id)]
        if let status { f["status"] = .string(status) }
        if let topic { f["topic"] = .string(topic) }
        f.merge(extra) { $1 }
        return Record(f)
    }
    func board() -> BoardGraph {
        var items = [rec("iter-01", "iteration")]
        for i in 0..<10 { items.append(rec("art-\(i)", "art", status: i == 3 ? "locked" : "candidate", extra: ["iteration": "iter-01"])) }
        items.append(rec("d-a", "decision", topic: "Tower", extra: ["art": .array((0..<10).map { JSONValue.string("art-\($0)") })]))
        for i in 0..<7 { items.append(rec("d-empty-\(i)", "decision", topic: "Tower")) }
        items.append(rec("d-b", "decision", status: "locked", topic: "Platform"))
        return BoardGraph(items: items, links: [])
    }
    @Test func aTopicListsItsDecisionsWithPicturesFirstAndAtMostEightPicturesEach() {
        let o = OutlineLayout.compute(board(), topic: "Tower")
        #expect(o.topics == 1)
        let rows = o.spots.filter { $0.id.hasPrefix("d-") }.sorted { $0.y < $1.y }
        #expect(rows.first?.id == "d-a" && rows.count == 8)
        #expect(o.spots.filter { $0.id.hasPrefix("art-") }.count == 8)
        // The locked picture is among the eight even though it is not first by name.
        #expect(o.spots.contains { $0.id == "art-3" })
        #expect(o.captions.first?.text == "Round 1")
        #expect(Set(o.spots.map(\.id)).count == o.spots.count)
    }
    @Test func allTopicsShowAFewRowsEachAndSayHowManyMoreThereAre() {
        let o = OutlineLayout.compute(board(), topic: nil)
        #expect(o.topics == 2)
        #expect(o.spots.filter { $0.id.hasPrefix("d-") && $0.id != "d-b" }.count == 5)
        #expect(o.captions.contains { $0.text.hasPrefix("+ 3 more decisions") })
        #expect(o.height > 0 && o.edges.allSatisfy { e in o.spots.contains { $0.id == e.from } && o.spots.contains { $0.id == e.to } })
    }
}
