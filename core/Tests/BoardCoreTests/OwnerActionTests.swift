import Foundation
import Testing
@testable import BoardCore

@Suite struct OwnerActions {
    @Test func lockingRecordsYourDecisionAndKeepsAProtectedCopy() throws {
        let f = try Fixture()
        let file = try f.picture("tower.png")
        let art = try f.ws.addArt(file, by: main)
        let d = try f.ws.addItem(.decision, title: "Glass lobby", fields: ["art": [.string(art.id)], "status": "chosen"], by: .owner)
        let locked = try f.ws.decide(d.id, rev: 1, to: .locked, why: "  Looks right to me ")
        #expect(locked.status == .locked)
        #expect(locked["quote"] == "Looks right to me"); #expect(locked["decidedOn"]?.stringValue == Workspace.today())
        #expect(locked["decision"]?.objectValue?["role"] == "owner")
        try FileManager.default.removeItem(at: file)
        guard case .kept = f.ws.original(of: art) else { Issue.record("no protected copy"); return }
        #expect(try f.errors.isEmpty)
    }
    @Test func unlockingKeepsTheHistory() throws {
        let f = try Fixture()
        let d = try f.ws.addItem(.decision, title: "x", fields: ["status": "locked"], by: .owner)
        let back = try f.ws.decide(d.id, rev: 1, to: .chosen)
        #expect(back.status == .chosen)
        #expect(try f.ws.activity().map(\.action).filter { $0.hasPrefix("mark") } == ["mark chosen"])
        #expect(try f.ws.activity().count == 2)
    }
    @Test func aSessionStillNeedsYourWordsToDecide() throws {
        let f = try Fixture()
        let d = try f.ws.addItem(.decision, title: "x", by: .owner)
        #expect(throws: CoreError.self) { try f.ws.decide(d.id, rev: 1, to: .locked, by: main) }
        #expect(throws: CoreError.self) { try f.ws.decide(d.id, rev: 1, to: .locked, why: "  ", by: main) }
        #expect(try f.ws.item(d.id).status == nil)
    }
    @Test func replacingMarksTheOldOneAndRecordsWhichTookOver() throws {
        let f = try Fixture()
        let old = try f.ws.addItem(.decision, title: "Old", fields: ["status": "chosen"], by: .owner)
        let new = try f.ws.addItem(.decision, title: "New", fields: ["status": "chosen"], by: .owner)
        let done = try f.ws.replace(old.id, rev: 1, with: new.id)
        #expect(done.item.status == .superseded)
        #expect(LinkState(done.link) == LinkState(from: new.id, to: old.id, label: "replaces"))
        #expect(throws: CoreError.self) { try f.ws.replace(new.id, rev: 1, with: new.id) }
        #expect(throws: CoreError.self) { try f.ws.replace(new.id, rev: 1, with: "nothing") }
        #expect(try f.ws.item(new.id).status == .chosen)
        #expect(try f.errors.isEmpty)
    }
    @Test func aDecisionCanBeUndoneAndRedoneByItsEntry() throws {
        let f = try Fixture()
        let d = try f.ws.addItem(.decision, title: "x", fields: ["status": "candidate"], by: .owner)
        let chosen = try f.ws.decide(d.id, rev: 1, to: .chosen, why: "go")
        let entry = try #require(f.ws.entryID(path: "items/\(d.id).json", rev: chosen.rev))
        let undone = try f.ws.undo(entry, by: .owner)
        #expect(undone.status == .candidate); #expect(undone["quote"] == nil)
        let redo = try #require(f.ws.entryID(path: "items/\(d.id).json", rev: undone.rev))
        #expect(try f.ws.undo(redo, by: .owner).status == .chosen)
        #expect(f.ws.entryID(path: "items/nothing.json", rev: 1) == nil)
    }
    @Test func todayIsADateTheBoardAccepts() {
        let today = Workspace.today()
        #expect(today.count == 10); #expect(today.split(separator: "-").count == 3)
    }
    @Test func resolvingNeedRecordsAnswerAndOptionalDecisionWithoutOrphans() throws {
        let f = try Fixture()
        let need = try f.ws.addItem(.need, title: "Do the eight people look right?", fields: ["askedBy": "lead", "topic": "Characters"], by: main)
        #expect(throws: CoreError.self) { try f.ws.resolveNeed(need.id, rev: 1, resolution: .answered("  "), by: .owner) }
        #expect(throws: CoreError.self) { try f.ws.resolveNeed(need.id, rev: 1, resolution: .notNeeded("done"), decision: .init(title: "x"), by: .owner) }
        #expect(throws: CoreError.self) {
            try f.ws.resolveNeed(need.id, rev: 1, resolution: .answered("Yes"), decision: .init(title: "Eight people", status: .chosen), by: main)
        }
        // Stale revision must fail before any decision is created.
        #expect(throws: CoreError.self) {
            try f.ws.resolveNeed(need.id, rev: 99, resolution: .answered("Yes"), decision: .init(title: "Eight people", status: .chosen, ownerSaid: "Yes"), by: main)
        }
        #expect(try f.ws.find(Query(type: .decision)).isEmpty)

        let res = try f.ws.resolveNeed(
            need.id, rev: 1,
            resolution: .answered("Yes, look right"),
            decision: .init(title: "Eight townspeople look", status: .chosen, ownerSaid: "Yes, look right"),
            by: main
        )
        #expect(res.need.isArchived)
        #expect(res.need["answer"] == "Yes, look right")
        let d = try #require(res.decision)
        #expect(res.need["decisionId"]?.stringValue == d.id)
        #expect(d["fromNeed"]?.stringValue == need.id)
        #expect(d.status == .chosen)
        #expect(d["quote"] == "Yes, look right")
        #expect(d.topic == "Characters")
        #expect(try f.errors.isEmpty)
    }
    @Test func questionsOpenThreeOrMoreDaysAreFlaggedAsStale() throws {
        let now = try #require(Library.parseISO8601("2026-12-28T12:00:00Z"))
        let fresh = Record(["id": "n1", "rev": 1, "type": "need", "title": "Fresh", "created": "2026-12-26T18:00:00Z"])
        let stale = Record(["id": "n2", "rev": 1, "type": "need", "title": "Stale", "created": "2026-12-25T10:00:00Z"])
        let archived = Record(["id": "n3", "rev": 2, "type": "need", "title": "Done", "created": "2026-12-20T10:00:00Z", "archived": true])
        #expect(Library.ageDays(of: fresh, now: now) == 1)
        #expect(!Library.isStaleNeed(fresh, now: now))
        #expect(Library.ageDays(of: stale, now: now) == 3)
        #expect(Library.isStaleNeed(stale, now: now))
        #expect(!Library.isStaleNeed(archived, now: now))
        #expect(Library([fresh, stale, archived]).staleNeeds(now: now).map(\.id) == ["n2"])
    }
}
