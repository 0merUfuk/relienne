import Foundation
import Testing
@testable import BoardCore

@Suite struct LibraryView {
    func record(_ id: String, _ type: String, status: String? = nil, topic: String? = "Tower", title: String? = nil, extra: Fields = [:]) -> Record {
        var f: Fields = ["id": .string(id), "type": .string(type), "title": .string(title ?? id)]
        if let status { f["status"] = .string(status) }
        if let topic { f["topic"] = .string(topic) }
        f.merge(extra) { $1 }
        return Record(f)
    }

    @Test func aPictureNamedByADecisionIsNotShownTwice() {
        let lib = Library([record("art-a", "art", status: "locked"), record("art-b", "art", status: "chosen"), record("art-c", "art", status: "candidate"),
                           record("d", "decision", status: "locked", extra: ["art": ["art-a"]])])
        #expect(lib.decided().map(\.id) == ["d", "art-b"])
        #expect(lib.candidates().map(\.id) == ["art-c"])
        #expect(lib.pictures(of: lib.all["d"]!).map(\.id) == ["art-a"])
    }
    @Test func lockedComesFirstThenTheNewest() {
        let lib = Library([record("old-lock", "decision", status: "locked", extra: ["decidedOn": "2026-11-28"]),
                           record("new-choice", "decision", status: "chosen", extra: ["decidedOn": "2026-11-30"]),
                           record("new-lock", "decision", status: "locked", extra: ["decidedOn": "2026-11-29"])])
        #expect(lib.decided().map(\.id) == ["new-lock", "old-lock", "new-choice"])
        #expect(lib.count(.locked) == 2); #expect(lib.count(.chosen) == 1)
    }
    @Test func archivedAndSupersededThingsLeaveTheWall() {
        let lib = Library([record("a", "decision", status: "locked", extra: ["archived": true]), record("b", "decision", status: "superseded")])
        #expect(lib.decided().isEmpty)
    }
    @Test func topicsAndSearchFilter() {
        let lib = Library([record("a", "decision", status: "chosen", topic: "Tools", title: "Big brush"),
                           record("b", "decision", status: "chosen", topic: "Environment", title: "Sunset", extra: ["quote": "Yes, lock them"]),
                           record("c", "decision", status: "chosen", topic: nil, title: "No topic")])
        #expect(lib.topics().map(\.name) == ["Environment", "Tools", "Other"])
        #expect(lib.decided(topic: "Tools").map(\.id) == ["a"])
        #expect(lib.decided(topic: "Other").map(\.id) == ["c"])
        #expect(lib.decided(search: "lock them").map(\.id) == ["b"])
    }
    @Test func openingADecisionsRoundLandsOnThePictureItChose() {
        let lib = Library([record("art-a", "art", status: "candidate"), record("art-b", "art", status: "locked"), record("art-c", "art", status: "locked"),
                           record("d", "decision", status: "locked", extra: ["art": ["art-c", "art-b"]])])
        // The round shows its pictures by name; the first of the decision's own pictures in that order is selected.
        #expect(lib.selection(keeping: "d", among: ["art-a", "art-b", "art-c"]) == "art-b")
        #expect(lib.selection(keeping: "d", among: ["art-a"]) == "art-a")
    }
    @Test func aDecisionTakenBackToCandidateStaysFindable() {
        let lib = Library([record("d", "decision", status: "candidate", topic: "Tower"), record("art-a", "art", status: "candidate", topic: "Tower"),
                           record("n", "note"), record("e", "decision", status: "chosen")])
        #expect(Set(lib.candidates().map(\.id)) == ["d", "art-a"])
        #expect(lib.candidates(topic: "Tower").count == 2)
        #expect(lib.decided().map(\.id) == ["e"])
    }
    @Test func theSelectionFollowsYouBetweenViews() {
        let lib = Library([record("art-a", "art", status: "locked", extra: ["iteration": "iter-05"]), record("d", "decision", status: "locked", extra: ["art": ["art-a"]]),
                           record("e", "decision", status: "chosen"), record("iter-05", "iteration", extra: ["iteration": "iter-05", "art": ["art-a"]])])
        #expect(lib.round(of: "d") == "iter-05"); #expect(lib.round(of: "e") == nil); #expect(lib.round(of: "iter-05") == "iter-05")
        #expect(lib.selection(keeping: "e", among: ["d", "e"]) == "e")
        #expect(lib.selection(keeping: "art-a", among: ["e", "d"]) == "d")     // the decision that shows that picture
        #expect(lib.selection(keeping: "gone", among: ["e", "d"]) == "e")
        #expect(lib.selection(keeping: nil, among: []) == nil)
    }
    @Test func roundsAreNewestFirstByNumberAndSearchSeesPictureNames() {
        let lib = Library([record("iter-09", "iteration", extra: ["iteration": "iter-09", "art": ["art-a"]]),
                           record("iter-100", "iteration", extra: ["iteration": "iter-100"]),
                           record("art-a", "art", status: "candidate", title: "Crow design")])
        #expect(lib.rounds().map(\.id) == ["iter-100", "iter-09"])
        #expect(lib.rounds(search: "crow").map(\.id) == ["iter-09"])
    }
    @Test func needsAreOrderedOldestFirstSoNewestIsLast() {
        let lib = Library([record("need-b", "need", topic: nil, title: "Second", extra: ["created": "2026-12-12T10:00:00Z"]),
                           record("need-a", "need", topic: nil, title: "First", extra: ["created": "2026-12-11T10:00:00Z"]),
                           record("need-c", "need", topic: nil, title: "Third", extra: ["created": "2026-12-13T10:00:00Z"])])
        #expect(lib.needs().map(\.id) == ["need-a", "need-b", "need-c"])
        #expect(lib.needs().last?.title == "Third")
    }
}
