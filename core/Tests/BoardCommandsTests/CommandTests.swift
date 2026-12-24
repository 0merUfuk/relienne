import BoardCore
import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import BoardCommands

/// A fresh board in its own folder, and a way to run the command against it as a session.
struct Shell {
    let folder: URL, board: URL
    let ws: Workspace
    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("canvas-cli-" + UUID().uuidString)
        board = folder.appendingPathComponent("Test Game.gamecanvas")
        ws = try Workspace.create(at: board, game: "Test Game")
    }
    func run(_ args: String..., session: String? = "main") -> CommandResult { run(args, session: session) }
    func run(_ args: [String], session: String? = "main") -> CommandResult {
        var env = ["CANVAS_FILE": board.path]
        env["CANVAS_SESSION"] = session
        return Command.run(args, environment: env, boardsFolder: folder)
    }
    func json(_ r: CommandResult) throws -> Fields { try JSONDecoder().decode(Fields.self, from: Data(r.output.utf8)) }
    func picture(_ name: String, shade: Double = 0.5) throws -> URL {
        let file = folder.appendingPathComponent(name)
        let c = CGContext(data: nil, width: 32, height: 18, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(red: shade, green: 0.4, blue: 0.2, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 32, height: 18))
        let dest = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, c.makeImage()!, nil); CGImageDestinationFinalize(dest)
        return file
    }
}

@Suite struct Reading {
    @Test func findFiltersAndPrintsTheRevision() throws {
        let s = try Shell()
        try s.ws.addItem(.decision, title: "Glass tower", id: "d1", fields: ["topic": "Tower", "status": "locked"], by: .owner)
        try s.ws.addItem(.decision, title: "Big brush", id: "d2", fields: ["topic": "Tools", "status": "chosen"], by: .owner)
        let tower = s.run("find", "--topic", "tower", "--status", "locked", session: nil)
        #expect(tower.code == 0); #expect(tower.output.contains("d1")); #expect(tower.output.contains("rev 1")); #expect(!tower.output.contains("d2"))
        let items = try s.json(s.run("find", "--text", "brush", "--json"))["items"]?.arrayValue
        #expect(items?.count == 1); #expect(items?.first?.objectValue?["id"] == "d2")
    }
    @Test func getShowsWhereAThingIsAndWhatItConnectsTo() throws {
        let s = try Shell()
        try s.ws.addItem(.note, title: "a", id: "a", by: .owner); try s.ws.addItem(.note, title: "b", id: "b", by: .owner)
        #expect(s.run("board", "new", "Look").code == 0)
        #expect(s.run("place", "a", "--board", "look").code == 0)
        #expect(s.run("link", "a", "b", "--label", "built from").code == 0)
        let got = try s.json(s.run("get", "a", "--json"))
        #expect(got["onCanvases"]?.arrayValue == ["Look"])
        #expect(got["connections"]?.arrayValue?.first?.objectValue?["label"] == "built from")
    }
    @Test func aMissingThingIsAPlainError() throws {
        let s = try Shell()
        let r = s.run("get", "nothing")
        #expect(r.code == 1); #expect(r.error.contains("not found"))
        #expect(try s.json(s.run("get", "nothing", "--json"))["error"]?.objectValue?["code"] == "not-found")
    }
}

@Suite struct Safety {
    @Test func everyChangeNeedsASessionNameAndNobodyCanPoseAsTheOwner() throws {
        let s = try Shell()
        #expect(s.run("add", "note", "hello", session: nil).code == 2)
        for name in ["owner", "Owner", "you", "  "] { #expect(s.run("add", "note", "hello", "--as", name, session: nil).code == 2) }
        #expect(try s.ws.find().isEmpty)
        #expect(s.run("add", "note", "hello", "--as", "slice", session: nil).code == 0)
        #expect(try s.ws.activity().last?.actor == "slice")
        #expect(try s.ws.activity().last?.role == "session")
    }
    @Test func aStaleRevisionIsRefusedWithItsOwnExitCode() throws {
        let s = try Shell()
        try s.ws.addItem(.note, title: "n", id: "n", by: .owner)
        #expect(s.run("update", "n", "--if-rev", "1", "--title", "one").code == 0)
        let late = s.run("update", "n", "--if-rev", "1", "--title", "two")
        #expect(late.code == 3); #expect(late.error.contains("Read it again"))
        #expect(try s.ws.item("n").title == "one")
        #expect(s.run("update", "n", "--title", "no revision").code == 2)
    }
    @Test func choosingOrLockingNeedsTheOwnersWords() throws {
        let s = try Shell()
        try s.ws.addItem(.decision, title: "Sunset", id: "d", by: .owner)
        for flag in ["--lock", "--choose"] {
            let r = s.run("decide", "d", "--if-rev", "1", flag)
            #expect(r.code != 0); #expect(r.error.contains("--owner-said"))
        }
        let locked = s.run("decide", "d", "--if-rev", "1", "--lock", "--owner-said", "Yes, lock them", "--page", "https://claude.ai/artifact/abc")
        #expect(locked.code == 0)
        let d = try s.ws.item("d")
        #expect(d.status == .locked); #expect(d["quote"] == "Yes, lock them"); #expect(d["page"] == "https://claude.ai/artifact/abc")
        #expect(s.run("update", "d", "--if-rev", "2", "--title", "changed").code == 1)   // locked: needs words too
        #expect(s.run("archive", "d", "--if-rev", "2").code == 1)
    }
    @Test func theOwnerCanSwitchSessionLockingAndAskingOff() throws {
        let s = try Shell()
        try s.ws.addItem(.decision, title: "x", id: "d", by: .owner)
        try s.ws.setSessionsMayLock(false, by: .owner); try s.ws.setSessionsMayAsk(false, by: .owner)
        #expect(s.run("decide", "d", "--if-rev", "1", "--lock", "--owner-said", "lock it").code == 1)
        #expect(s.run("need", "Look at this").code == 1)
        #expect(try s.ws.find().count == 1)
    }
    @Test func changingASettingKeepsFieldsFromANewerVersion() throws {
        let s = try Shell()
        let file = s.board.appendingPathComponent("manifest.json")
        var m = try JSONDecoder().decode(Fields.self, from: Data(contentsOf: file)); m["future"] = "kept"
        try JSONEncoder().encode(m).write(to: file)
        try s.ws.setSessionsMayLock(false, by: .owner)
        #expect(try JSONDecoder().decode(Fields.self, from: Data(contentsOf: file))["future"] == "kept")
    }
    @Test func mistypedOptionsAreRefusedNotIgnored() throws {
        let s = try Shell()
        try s.ws.addItem(.decision, title: "x", id: "d", by: .owner)
        let r = s.run("decide", "d", "--if-rev", "1", "--lock", "--owner-sad", "oops")
        #expect(r.code == 2); #expect(r.error.contains("--owner-sad"))
        #expect(s.run("find", "--statuss", "locked").code == 2)
        #expect(s.run("update", "d", "--if-rev", "1").code == 2)            // nothing to change
        #expect(s.run("frobnicate").code == 2)
    }
    @Test func onlySecureWebPagesAreStored() throws {
        let s = try Shell()
        for bad in ["http://example.com", "file:///etc/passwd", "javascript:alert(1)", "not a url"] {
            #expect(s.run("need", "t", "--page", bad).code == 2)
        }
        #expect(try s.ws.find().isEmpty)
    }
}

@Suite struct Writing {
    @Test func picturesDecisionsAndNeedsCanBeAdded() throws {
        let s = try Shell()
        let added = try s.json(s.run("add", "art", try s.picture("a.png").path, "--iter", "iter-05", "--topic", "Tower", "--json"))
        let art = try #require(added["item"]?.objectValue?["id"]?.stringValue)
        #expect(art.hasPrefix("art-"))
        #expect(s.run("add", "decision", "Tower look", "--art", art, "--topic", "Tower", "--id", "tower-look").code == 0)
        #expect(try s.ws.item("tower-look")["art"] == [.string(art)])
        #expect(s.run("add", "decision", "bad", "--art", "art-missing").code == 1)
        #expect(s.run("need", "Slice review", "--text", "What's missing?", "--page", "https://claude.ai/artifact/x").code == 0)
        let need = try #require(Library(try s.ws.find()).needs().first)
        #expect(need.title == "Slice review"); #expect(need["askedBy"] == "main")
        #expect(s.run("need", "--done", need.id, "--if-rev", "1").code == 0)
        #expect(Library(try s.ws.find(Query(includeArchived: true))).needs().isEmpty)
        #expect(try s.ws.check().isEmpty)
    }
    @Test func cardsGoToACanvasByNameWithoutLandingOnEachOther() throws {
        let s = try Shell()
        for id in ["a", "b"] { try s.ws.addItem(.note, title: id, id: id, by: .owner) }
        #expect(s.run("board", "new", "Times of day").code == 0)
        #expect(s.run("place", "a", "--board", "times of day").code == 0)
        #expect(s.run("place", "b", "--board", "Times of day").code == 0)
        let board = try #require(s.ws.boards().first?.id)
        let cards = s.ws.cards(on: board).compactMap(CardState.init)
        #expect(cards.count == 2); #expect(!cards[0].frame.intersects(cards[1].frame))
        #expect(s.run("place", "a", "--board", "times of day", "--x", "900", "--y", "40").code == 0)   // moves it
        #expect(s.ws.cards(on: board).first { $0.id == "a" }.flatMap(CardState.init)?.x == 900)
        #expect(s.run("unplace", "a", "--board", "times of day").code == 0)
        #expect(s.ws.cards(on: board).map(\.id) == ["b"])
        #expect(s.run("place", "b", "--board", "nowhere").code == 1)
    }
    @Test func aChangeCanBeSeenAndUndone() throws {
        let s = try Shell()
        try s.ws.addItem(.note, title: "before", id: "n", by: .owner)
        _ = s.run("update", "n", "--if-rev", "1", "--title", "after")
        let entries = try s.json(s.run("activity", "--limit", "1", "--json"))["activity"]?.arrayValue
        let entry = try #require(entries?.first?.objectValue?["entry"]?.stringValue)
        #expect(s.run("undo", entry).code == 0)
        #expect(try s.ws.item("n").title == "before")
    }
    @Test func aBatchCanBeTriedFirstAndStopsAtTheFirstProblem() throws {
        let s = try Shell()
        let file = s.folder.appendingPathComponent("changes.json")
        try Data(#"[["add","note","one","--id","n1"],["board","new","Plans"],["place","n1","--board","Plans"],["place","missing","--board","Plans"],["add","note","never","--id","n2"]]"#.utf8).write(to: file)
        let dry = s.run("apply", file.path, "--dry-run")
        #expect(dry.code == 1); #expect(dry.output.contains("3 of 5"))
        #expect(try s.ws.find().isEmpty); #expect(s.ws.boards().isEmpty)          // nothing really happened
        let real = s.run("apply", file.path)
        #expect(real.code == 1); #expect(real.output.contains("3 of 5"))
        #expect(try s.ws.find().map(\.id) == ["n1"])
    }
    @Test func helpExplainsTheRulesAndSchemaAndCheckWork() throws {
        let s = try Shell()
        let help = s.run("help", session: nil)
        #expect(help.code == 0); #expect(help.output.contains("Relienne")); #expect(help.output.contains("~/Documents/Relienne")); #expect(help.output.contains("--owner-said")); #expect(help.output.contains("exit code 3"))
        #expect(s.run("schema", session: nil).output.contains("\"$defs\""))
        #expect(s.run("check", session: nil).code == 0)
    }
    @Test func theOnlyBoardIsUsedAndSeveralMustBeNamed() throws {
        let s = try Shell()
        #expect(Command.run(["find"], environment: [:], boardsFolder: s.folder).code == 0)
        _ = try Workspace.create(at: s.folder.appendingPathComponent("Other.gamecanvas"), game: "Other")
        let two = Command.run(["find"], environment: [:], boardsFolder: s.folder)
        #expect(two.code == 2); #expect(two.error.contains("--game"))
        #expect(Command.run(["find", "--game", "Test Game"], environment: [:], boardsFolder: s.folder).code == 0)
    }
}

@Suite struct Purposes {
    @Test func aSessionSuggestsAndOnlyTheOwnersWordsConfirm() throws {
        let shell = try Shell()
        let picture = try shell.picture("squeegee")
        let added = try shell.json(shell.run("add", "art", picture.path, "--json"))
        let art = try #require(added["item"]?.objectValue?["id"]?.stringValue)
        #expect(shell.run("purpose", "add", "Pull it dry", "--job", "Do the work", "--part", "Tools", "--art", art, "--id", "use-dry").code == 0)
        #expect(shell.run("purpose", "jobs", "Do the work").code == 0)
        let tree = shell.run("purpose")
        #expect(tree.output.contains("Pull it dry"))
        #expect(tree.output.contains("not sorted yet: 0"))
        #expect(shell.run("purpose", "confirm", "use-dry", "--if-rev", "1").code == 1)
        #expect(shell.run("purpose", "confirm", "use-dry", "--if-rev", "1", "--owner-said", "yes, that one").code == 0)
        #expect(shell.run("purpose", "take", "use-dry", "--art", art).code == 1)
        #expect(shell.run("purpose", "edit", "use-dry", "--if-rev", "1", "--title", "x", "--owner-said", "rename").code == 3)
        #expect(shell.run("check").code == 0)
    }
}
