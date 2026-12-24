import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import BoardCore

/// A throwaway board plus a folder of generated pictures.
struct Fixture {
    let ws: Workspace
    let art: URL
    init() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("boardcore-\(UUID().uuidString)")
        art = root.appendingPathComponent("art")
        try FileManager.default.createDirectory(at: art, withIntermediateDirectories: true)
        ws = try Workspace.create(at: root.appendingPathComponent("Test.\(Product.packageExtension)"), game: "Test Game")
    }
    func picture(_ name: String, shade: CGFloat = 0.5) throws -> URL {
        let url = art.appendingPathComponent(name)
        let ctx = CGContext(data: nil, width: 64, height: 36, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: shade, green: 0.3, blue: 0.2, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 36))
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, nil); #expect(CGImageDestinationFinalize(dest))
        return url
    }
    var errors: [Problem] { get throws { try ws.check().filter { $0.severity == .error } } }
}

let main = Actor.session("main")

@Suite struct Revisions {
    @Test func staleSaveIsRefusedAndNothingIsOverwritten() throws {
        let f = try Fixture()
        let note = try f.ws.addItem(.note, title: "Finale at sunset", by: .owner)
        try f.ws.update(note.id, rev: 1, set: ["title": "Edited by the slice session"], by: .session("slice"))
        #expect(throws: CoreError.stale(id: note.id, expected: 1, current: 2)) {
            try f.ws.update(note.id, rev: 1, set: ["title": "Mine"], by: .owner)
        }
        #expect(try f.ws.item(note.id).title == "Edited by the slice session")
    }
    @Test func creatingTheSameIdTwiceFails() throws {
        let f = try Fixture()
        try f.ws.addItem(.note, title: "one", id: "note-a", by: .owner)
        #expect(throws: CoreError.alreadyExists("items/note-a.json")) { try f.ws.addItem(.note, title: "two", id: "note-a", by: .owner) }
    }
    @Test func reservedFieldsCannotBeSet() throws {
        let f = try Fixture()
        let n = try f.ws.addItem(.note, title: "n", fields: ["rev": 99, "decision": ["role": "owner"]], by: main)
        #expect(n.rev == 1); #expect(n["decision"] == nil)
        #expect(throws: CoreError.self) { try f.ws.update(n.id, rev: 1, set: ["decision": ["role": "owner"]], by: main) }
        #expect(throws: CoreError.self) { try f.ws.update(n.id, rev: 1, set: ["type": "art"], by: main) }
    }
}

@Suite struct Locking {
    @Test func aSessionNeedsTheOwnersWordsToLock() throws {
        let f = try Fixture()
        let a = try f.ws.addArt(try f.picture("a.png"), title: "Sunset light", by: main)
        #expect(a.status == .candidate)
        #expect(throws: CoreError.self) { try f.ws.setStatus(a.id, rev: a.rev, to: .locked, by: main) }
        #expect(throws: CoreError.self) { try f.ws.setStatus(a.id, rev: a.rev, to: .locked, by: main, ownerSaid: "   ") }
        let locked = try f.ws.setStatus(a.id, rev: a.rev, to: .locked, by: main, ownerSaid: "Yes, lock them")
        #expect(locked.status == .locked)
        #expect(locked["decision"]?.objectValue?["ownerSaid"] == "Yes, lock them")
        #expect(locked["decision"]?.objectValue?["by"] == "main")
    }
    @Test func creatingSomethingAlreadyLockedFollowsTheSameRule() throws {
        let f = try Fixture()
        #expect(throws: CoreError.self) { try f.ws.addItem(.decision, title: "Sneaky", fields: ["status": "locked"], by: main) }
        #expect(try f.ws.find().isEmpty)
    }
    @Test func aLockedThingCannotBeChangedBySessionsWithoutWords() throws {
        let f = try Fixture()
        let d = try f.ws.addItem(.decision, title: "Glass tower", fields: ["status": "locked"], by: .owner)
        #expect(throws: CoreError.self) { try f.ws.update(d.id, rev: 1, set: ["title": "Cream bays"], by: main) }
        #expect(throws: CoreError.self) { try f.ws.archive(d.id, rev: 1, by: main) }
        #expect(throws: CoreError.self) { try f.ws.setStatus(d.id, rev: 1, to: .candidate, by: main) }
        #expect(try f.ws.item(d.id) == d)
        try f.ws.setStatus(d.id, rev: 1, to: .chosen, by: main, ownerSaid: "unlock it")
    }
    @Test func theOwnerCanTurnSessionLockingOff() throws {
        let f = try Fixture()
        #expect(throws: CoreError.self) { try f.ws.setSessionsMayLock(false, by: main) }
        try f.ws.setSessionsMayLock(false, by: .owner)
        let d = try f.ws.addItem(.decision, title: "x", by: main)
        #expect(throws: CoreError.self) { try f.ws.setStatus(d.id, rev: 1, to: .locked, by: main, ownerSaid: "lock it") }
        #expect(try f.ws.setStatus(d.id, rev: 1, to: .locked, by: .owner).status == .locked)
    }
    @Test func lockingKeepsAProtectedCopyThatSurvivesTheOriginalMoving() throws {
        let f = try Fixture()
        let file = try f.picture("tower.png")
        let art = try f.ws.addArt(file, by: main)
        let decision = try f.ws.addItem(.decision, title: "Tower", fields: ["art": [.string(art.id)]], by: main)
        try f.ws.setStatus(decision.id, rev: 1, to: .locked, by: .owner)
        #expect(f.ws.original(of: art) == .original(file.standardizedFileURL))
        try FileManager.default.removeItem(at: file)   // a worktree being removed
        guard case .kept(let copy) = f.ws.original(of: art) else { Issue.record("no protected copy"); return }
        #expect(try Workspace.fingerprint(of: copy) == art["files"]?.arrayValue?.first?.objectValue?["fingerprint"]?.stringValue)
        #expect(try f.errors.isEmpty)
    }
    @Test func nothingCanBeLockedIfNoCopyCanBeMade() throws {
        let f = try Fixture()
        let file = try f.picture("gone.png")
        let art = try f.ws.addArt(file, by: main)
        try FileManager.default.removeItem(at: file)
        #expect(throws: CoreError.self) { try f.ws.setStatus(art.id, rev: 1, to: .locked, by: .owner) }
        #expect(try f.ws.item(art.id).status == .candidate)
        #expect(f.ws.original(of: art) == .missing)
    }
}

@Suite struct Pictures {
    @Test func theSamePictureFromTwoFoldersIsOneItem() throws {
        let f = try Fixture()
        let first = try f.picture("a.png")
        let second = f.art.appendingPathComponent("copy-in-another-worktree.png")
        try FileManager.default.copyItem(at: first, to: second)
        let a = try f.ws.addArt(first, title: "Sea", by: main)
        let b = try f.ws.addArt(second, by: .session("slice"))
        #expect(a.id == b.id); #expect(b.title == "Sea")
        #expect(try f.ws.find(Query(type: .art)).count == 1)
        #expect(b["files"]?.arrayValue?.first?.objectValue?["paths"]?.arrayValue?.count == 2)
        try FileManager.default.removeItem(at: first)
        #expect(f.ws.original(of: b) == .original(second.standardizedFileURL))
    }
    @Test func aSavedPreviewIsMade() throws {
        let f = try Fixture()
        let a = try f.ws.addArt(try f.picture("a.png"), by: main)
        let thumb = a["files"]!.arrayValue![0].objectValue!["thumb"]!.stringValue!
        #expect(FileManager.default.fileExists(atPath: f.ws.url.appendingPathComponent(thumb).path))
    }
    @Test func aPictureCannotBeSwappedUnderALockedDecision() throws {
        let f = try Fixture()
        let art = try f.ws.addArt(try f.picture("approved.png", shade: 0.2), by: main)
        let other = try f.ws.addArt(try f.picture("other.png", shade: 0.9), by: main)
        let d = try f.ws.addItem(.decision, title: "Tower", fields: ["art": [.string(art.id)]], by: .owner)
        try f.ws.setStatus(d.id, rev: 1, to: .locked, by: .owner)
        for actor in [main, .owner] {
            #expect(throws: CoreError.self) { try f.ws.update(art.id, rev: 1, set: ["files": other["files"]!], by: actor) }
            #expect(throws: CoreError.self) { try f.ws.update(art.id, rev: 1, set: ["files": .null], by: actor) }
        }
        #expect(try f.ws.item(art.id) == art)
    }
    @Test func aFileThatIsNotAPictureIsRefused() throws {
        let f = try Fixture()
        let txt = f.art.appendingPathComponent("notes.txt"); try Data("hello".utf8).write(to: txt)
        #expect(throws: CoreError.self) { try f.ws.addArt(txt, by: main) }
    }
}

@Suite struct Canvases {
    @Test func removingACardKeepsTheItemAndItCanComeBack() throws {
        let f = try Fixture()
        let n = try f.ws.addItem(.note, title: "n", by: .owner)
        try f.ws.createBoard("look", title: "Look", by: .owner)
        let card = try f.ws.place(n.id, on: "look", x: 10, y: 20, width: 200, by: .owner)
        #expect(throws: CoreError.self) { try f.ws.place(n.id, on: "look", x: 0, y: 0, width: 200, by: main) }
        let gone = try f.ws.removeFromBoard(n.id, on: "look", rev: card.rev, by: .owner)
        #expect(f.ws.cards(on: "look").isEmpty)
        #expect(try f.ws.item(n.id).title == "n")
        let back = try f.ws.place(n.id, on: "look", x: 50, y: 60, width: 200, by: main)
        #expect(back.rev == gone.rev + 1)           // revisions never restart, so old saves stay stale
        #expect(f.ws.cards(on: "look").count == 1)
    }
    @Test func linksAndCardsMustPointAtRealThings() throws {
        let f = try Fixture()
        let n = try f.ws.addItem(.note, title: "n", by: .owner)
        #expect(throws: CoreError.self) { try f.ws.link(n.id, "note-missing", label: "built from", by: main) }
        #expect(throws: CoreError.self) { try f.ws.link(n.id, n.id, label: "self", by: main) }
        #expect(throws: CoreError.self) { try f.ws.place(n.id, on: "nowhere", x: 0, y: 0, width: 1, by: main) }
    }
}

@Suite struct Safety {
    @Test(arguments: ["../escape", "a/b", "", "-x", "UPPER", "dot.json", String(repeating: "a", count: 81)])
    func unsafeIdsAreRefused(_ id: String) throws {
        let f = try Fixture()
        #expect(throws: CoreError.self) { try f.ws.addItem(.note, title: "n", id: id, by: main) }
        #expect(throws: CoreError.self) { try f.ws.item(id) }
    }
    @Test func aForgedFingerprintCannotBecomeAPath() throws {
        let f = try Fixture()
        let files: JSONValue = [["fingerprint": "../../outside", "paths": []]]
        #expect(throws: CoreError.self) { try f.ws.addItem(.art, title: "bad", fields: ["files": files], by: main) }
    }
    @Test func unknownFieldsSurviveARewrite() throws {
        let f = try Fixture()
        let n = try f.ws.addItem(.note, title: "n", fields: ["x-newer-tool": ["weight": 1.5, "tags": ["a"]]], by: main)
        let e = try f.ws.update(n.id, rev: 1, set: ["title": "edited"], by: .owner)
        #expect(e["x-newer-tool"] == n["x-newer-tool"])
        #expect(try f.ws.item(n.id)["x-newer-tool"] == n["x-newer-tool"])
    }
    @Test func aNewerFormatIsRefused() throws {
        let f = try Fixture()
        try Data(#"{"format":99,"game":"x"}"#.utf8).write(to: f.ws.url.appendingPathComponent("manifest.json"))
        #expect(throws: CoreError.unsupportedFormat(99)) { try Workspace.open(at: f.ws.url) }
    }
    @Test func wrongValuesAreRefused() throws {
        let f = try Fixture()
        #expect(throws: CoreError.self) { try f.ws.addItem(.note, title: "  ", by: main) }
        #expect(throws: CoreError.self) { try f.ws.addItem(.note, title: "n", fields: ["status": "done"], by: main) }
        #expect(throws: CoreError.self) { try f.ws.addItem(.note, title: "n", fields: ["art": "not-a-list"], by: main) }
    }
}

@Suite struct History {
    @Test func undoRestoresTheOldValueAndIsRefusedAfterANewerChange() throws {
        let f = try Fixture()
        let d = try f.ws.addItem(.decision, title: "Haze", fields: ["status": "chosen"], by: .owner)
        try f.ws.setStatus(d.id, rev: 1, to: .locked, by: main, ownerSaid: "lock it")
        let lock = try #require(try f.ws.activity().last)
        #expect(throws: CoreError.self) { try f.ws.undo(lock.entry, by: main) }      // undoing a lock is changing a locked thing
        let undone = try f.ws.undo(lock.entry, by: .owner)
        #expect(undone.status == .chosen); #expect(undone.rev == 3)
        #expect(throws: CoreError.self) { try f.ws.undo(lock.entry, by: .owner) }     // changed since
        #expect(try f.ws.activity().count == 3)                                        // history only grows
        #expect(try f.errors.isEmpty)
    }
    @Test func undoingAnAdditionHidesItWithoutDeleting() throws {
        let f = try Fixture()
        let n = try f.ws.addItem(.note, title: "n", by: main)
        try f.ws.undo(try f.ws.activity().last!.entry, by: .owner)
        #expect(try f.ws.find().isEmpty)
        #expect(try f.ws.item(n.id).isArchived)
        #expect(try f.ws.find(Query(includeArchived: true)).count == 1)
    }
}

@Suite struct InterruptedWrites {
    /// What a force quit leaves behind: the change is in the log, but the file was never replaced.
    func interrupt(_ f: Fixture, _ id: String, title: String) throws -> String {
        let current = try f.ws.item(id)
        var after = current.fields; after["title"] = .string(title); after["rev"] = .int(current.rev + 1)
        let entry = ActivityEntry(entry: "a-interrupted", at: "2026-11-30T00:00:00.000Z", role: "session", actor: "main", action: "edit",
                                  path: "items/\(id).json", fromRev: current.rev, toRev: current.rev + 1, ownerSaid: nil, before: current.fields, after: after)
        try Disk.appendLine(f.ws.logURL, JSONValue.encoder(pretty: false).encode(entry))
        return entry.entry
    }

    @Test func aChangeThatNeverSavedIsNotShownAsHistory() throws {
        let f = try Fixture()
        let n = try f.ws.addItem(.note, title: "one", by: .owner)
        let ghost = try interrupt(f, n.id, title: "never saved")
        #expect(try !f.ws.activity().contains { $0.entry == ghost })
        try f.ws.update(n.id, rev: 1, set: ["title": "two"], by: .owner)
        #expect(try f.ws.activity().map(\.toRev) == [1, 2])
        #expect(try !f.ws.activity().contains { $0.entry == ghost })
        #expect(try f.errors.isEmpty)
    }

    @Test func undoingAChangeThatNeverSavedCannotRevertARealOne() throws {
        let f = try Fixture()
        let n = try f.ws.addItem(.note, title: "one", by: .owner)
        let ghost = try interrupt(f, n.id, title: "never saved")
        try f.ws.update(n.id, rev: 1, set: ["title": "the real second version"], by: .owner)
        #expect(throws: CoreError.self) { try f.ws.undo(ghost, by: .owner) }
        #expect(try f.ws.item(n.id).title == "the real second version")
    }
}

@Suite struct HealthCheck {
    @Test func handEditsAreNoticedEvenWhenTheRevisionIsUnchanged() throws {
        let f = try Fixture()
        let n = try f.ws.addItem(.note, title: "original", by: .owner)
        #expect(try f.ws.check().isEmpty)
        let file = f.ws.url.appendingPathComponent("items/\(n.id).json")
        let text = try String(contentsOf: file, encoding: .utf8).replacingOccurrences(of: "original", with: "tampered")
        try Data(text.utf8).write(to: file)
        #expect(try f.errors.contains { $0.message.contains("without going through the core") })
    }
    @Test func brokenAndMissingFilesAreReportedAndDoNotHideTheRest() throws {
        let f = try Fixture()
        let a = try f.ws.addItem(.note, title: "a", by: .owner)
        try f.ws.addItem(.note, title: "b", by: .owner)
        try Data("{ half".utf8).write(to: f.ws.url.appendingPathComponent("items/\(a.id).json"))
        #expect(try f.ws.find().count == 1)
        #expect(try f.errors.contains { $0.path == "items/\(a.id).json" })
    }
    @Test func aTornLogLineDoesNotSwallowTheNextOne() throws {
        let f = try Fixture()
        try f.ws.addItem(.note, title: "a", by: .owner)
        let handle = try FileHandle(forWritingTo: f.ws.logURL); try handle.seekToEnd(); try handle.write(contentsOf: Data(#"{"entry":"torn"#.utf8)); try handle.close()
        try f.ws.addItem(.note, title: "b", by: .owner)
        #expect(try f.ws.activity().count == 2)
        #expect(try f.ws.check().map(\.severity) == [.warning])
    }
}

@Suite struct FindingAndFormat {
    @Test func findFiltersByTypeTopicStatusAndText() throws {
        let f = try Fixture()
        try f.ws.addItem(.decision, title: "Glass lobby", fields: ["topic": "Tower", "status": "chosen"], by: .owner)
        try f.ws.addItem(.decision, title: "Sunset light", fields: ["topic": "Environment", "status": "locked", "quote": "Yes, lock them."], by: .owner)
        #expect(try f.ws.find(Query(topic: "tower")).map(\.title) == ["Glass lobby"])
        #expect(try f.ws.find(Query(status: .locked)).map(\.title) == ["Sunset light"])
        #expect(try f.ws.find(Query(text: "lock them")).map(\.title) == ["Sunset light"])
        #expect(try f.ws.find(Query(type: .note)).isEmpty)
    }
    @Test func thePublishedSchemaListsWhatTheValidatorRequires() throws {
        let defs = try #require(Schema.jsonSchema().objectValue?["$defs"]?.objectValue)
        for kind in RecordKind.allCases {
            let listed: [JSONValue]? = defs[kind.rawValue]?.objectValue?["required"]?.arrayValue
            let required = try #require(listed).compactMap(\.stringValue)
            #expect(required == Schema.fields(kind).filter(\.required).map(\.name))
            for name in required where name != "id" && name != "rev" {
                var fields: Fields = ["id": "x", "rev": 1, "format": 1, "created": "t", "updated": "t", "type": "note", "title": "t",
                                      "from": "a", "to": "b", "label": "l", "item": "a", "x": 1, "y": 1, "width": 1, "height": 1]
                fields[name] = nil
                #expect(throws: CoreError.self, "\(kind) without \(name)") { try Schema.validate(Record(fields), kind: kind) }
            }
        }
    }
    @Test func productIdentityAndBoardsFolderFallback() throws {
        #expect(Product.name == "Relienne")
        #expect(Product.packageExtension == "gamecanvas")
        #expect(Schema.jsonSchema().objectValue?["title"]?.stringValue == "Relienne board format \(Product.formatVersion)")

        let fm = FileManager.default
        let docs = fm.temporaryDirectory.appendingPathComponent("relienne-docs-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: docs) }
        try fm.createDirectory(at: docs, withIntermediateDirectories: true)

        // Fresh setup prefers ~/Documents/Relienne.
        #expect(Product.defaultBoardsFolder(in: docs).standardizedFileURL.path == docs.appendingPathComponent("Relienne").standardizedFileURL.path)

        // Existing ~/Documents/Game Canvas folder is preserved automatically when Relienne does not exist.
        let legacy = docs.appendingPathComponent("Game Canvas")
        try fm.createDirectory(at: legacy, withIntermediateDirectories: true)
        #expect(Product.defaultBoardsFolder(in: docs).standardizedFileURL.path == legacy.standardizedFileURL.path)

        // Once ~/Documents/Relienne exists, it takes precedence over legacy.
        let preferred = docs.appendingPathComponent("Relienne")
        try fm.createDirectory(at: preferred, withIntermediateDirectories: true)
        #expect(Product.defaultBoardsFolder(in: docs).standardizedFileURL.path == preferred.standardizedFileURL.path)
    }
}
