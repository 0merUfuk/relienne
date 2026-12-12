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
}
