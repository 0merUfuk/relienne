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
