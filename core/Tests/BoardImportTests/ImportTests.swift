import BoardCore
import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import BoardImport

/// The sentence shapes below are copied from the real notes, with the file names each round really has.
@Suite struct DecisionLines {
    func parse(_ body: String, _ files: [String]) -> DecisionLine.Parsed? {
        DecisionLine.parse("**Decision (owner, 2026-11-28):** \(body)", files: files)
    }
    let frames = ["01-a.png", "01-a--v2.png", "02-b.png", "02-b--v2.png", "03-c.png", "03-c--v2.png", "04-d.png", "04-d--v2.png",
                  "05-e.png", "05-e--v2.png", "06-f-redo.png", "06-f-redo--v2.png"]

    @Test func aListBeforeTheVerb() throws {
        let p = try #require(parse("01, 02, 03 v2, 04 and 06 v2 are locked as look targets.", frames))
        #expect(p.picks == ["01-a", "02-b", "03-c--v2", "04-d", "06-f-redo--v2"]); #expect(p.doubt == nil); #expect(p.status == .locked)
    }
    @Test func aSecondSentenceIsNotReadAsMorePicks() throws {
        let p = try #require(parse("01, 02, 03 v2, 05 and 06 are locked. 01 and 05 are rig reference only; the player never goes to the roof.", frames))
        #expect(p.picks == ["01-a", "02-b", "03-c--v2", "05-e", "06-f-redo"])
    }
    @Test func aListAfterAColon() throws {
        let p = try #require(parse("all four picks above are locked as look targets: 01, 02 v2, 03, and 04 v2.", frames))
        #expect(p.picks == ["01-a", "02-b--v2", "03-c", "04-d--v2"])
    }
    @Test func fileNamesInBackticksAndNothingAfterTheVerb() throws {
        let p = try #require(parse("`07-brush-tiers-onebuild.png` is locked and replaces `06-brush-tiers-pro.png`.", ["06-brush-tiers-pro.png", "07-brush-tiers-onebuild.png"]))
        #expect(p.picks == ["07-brush-tiers-onebuild"])
    }
    @Test func letterNumbersWithVersionsAndTheOwnersWords() throws {
        let files = ["N1-noon-sea.png", "N1-noon-sea--v2.png", "N2-noon-city.png", "N2-noon-city--v2.png", "L1-late-sea.png", "L1-late-sea--v2.png"]
        let p = try #require(DecisionLine.parse(#"**Decision (owner, 2026-11-29, "Yes, lock them"):** N1 v1 + N2 v2 (noon) and L1 v1 (late afternoon) are locked as the backdrops of scenes Env_Noon."#, files: files))
        #expect(p.picks == ["N1-noon-sea", "N2-noon-city--v2", "L1-late-sea"]); #expect(p.quote == "Yes, lock them"); #expect(p.date == "2026-11-29")
    }
    @Test func fullNamesWithoutBackticks() throws {
        let p = try #require(parse("P1-sea-half--v2 and P2-city-half--v2 are locked as the morning backdrop.", ["P1-sea-half.png", "P1-sea-half--v2.png", "P2-city-half--v2.png"]))
        #expect(p.picks == ["P1-sea-half--v2", "P2-city-half--v2"])
    }
    @Test(arguments: ["all six picks above are locked as look targets.", "take 1 of all four ladders is locked as the tier look target.",
                      "frames 01–04 v2 are locked as look targets.", "09 is locked.", "the ladder is locked."])
    func unclearSentencesAreNeverGuessed(_ body: String) throws {
        let p = try #require(parse(body, frames))
        #expect(p.picks.isEmpty); #expect(p.doubt != nil)
    }
    @Test func oneNameMatchingTwoPicturesIsADoubt() throws {
        let p = try #require(parse("01 is locked.", ["01-a.png", "01-b.png"]))
        #expect(p.picks.isEmpty); #expect(p.doubt?.contains("more than one") == true)
    }
    @Test func otherBoldLinesAreIgnored() {
        #expect(DecisionLine.parse("**Picked:** N1 v1, N2 v2.", files: []) == nil)
    }
}

@Suite struct LogEntries {
    @Test func aHeadlineWithOwnerAndDateIsClear() throws {
        let e = try #require(Log.entry(#"- **Facade locked: pure glass with hairline seams** (owner, 2026-11-29). Floor-to-floor coated glass."#, number: 3))
        #expect(e.title == "Facade locked: pure glass with hairline seams"); #expect(e.status == .locked); #expect(e.date == "2026-11-29"); #expect(e.doubt == nil)
    }
    @Test func quoteLinkAndRoundAreRead() throws {
        let e = try #require(Log.entry(#"- **Tower shape** (owner, 2026-11-29: "straight (box)", from https://claude.ai/artifact/AbC123, iter-93):"#, number: 1))
        #expect(e.quote == "straight (box)"); #expect(e.page == "https://claude.ai/artifact/AbC123"); #expect(e.iteration == "iter-93"); #expect(e.status == .chosen)
    }
    @Test func aDecidedHeadingIsClear() throws {
        let e = try #require(Log.entry("## Step 7 decided — Water gauge: A, the sunlit edge (2026-11-29)", number: 1))
        #expect(e.title == "Water gauge: A, the sunlit edge"); #expect(e.doubt == nil)
    }
    @Test func replacingSomethingIsFlagged() throws {
        let e = try #require(Log.entry("- **No cradle obstacles** (owner, 2026-11-29). The living obstacles were rejected.", number: 1))
        #expect(e.doubt != nil)
    }
    @Test func otherOwnerBulletsNeedAReview() throws {
        let e = try #require(Log.entry("- **Full-glass idea**: the owner approved a look.", number: 1))
        #expect(e.doubt != nil)
    }
    @Test func commentaryIndentedAndPlainLinesAreSkipped() {
        for line in ["- **Owner:** \"let's plan the slice\"", "  - **Silhouette:** a straight box (owner, 2026-11-29)", "Owner chose it.", "- a bullet without a bold title, owner"] {
            #expect(Log.entry(line, number: 1) == nil, "\(line)")
        }
    }
    @Test func aBareLockedBulletBorrowsItsSectionName() throws {
        let entries = Log.parse("## Step 10 — Washer and tools: first answers (2026-11-29)\n- **Locked** (owner, 2026-11-28): all.\n")
        #expect(entries.first?.title == "Washer and tools: first answers: locked")
    }
}

/// A made-up game folder with two copies, like a main checkout and a session worktree.
struct Game {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("import-\(UUID().uuidString)")
    var sources: [GameSource] {
        ["session", "main"].map { GameSource(label: $0, genContents: root.appendingPathComponent("\($0)/gen-contents"), log: root.appendingPathComponent("\($0)/log.md")) }
    }
    @discardableResult
    func picture(_ copy: String, _ path: String, shade: CGFloat) throws -> URL {
        let url = root.appendingPathComponent("\(copy)/gen-contents/\(path)")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let ctx = CGContext(data: nil, width: 48, height: 27, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: shade, green: 0.4, blue: 0.1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 48, height: 27))
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, nil); #expect(CGImageDestinationFinalize(dest))
        return url
    }
    func text(_ path: String, _ content: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(content.utf8).write(to: url)
    }
    func standard() throws {
        for copy in ["session", "main"] {
            try picture(copy, "iter-90/01-cradle.png", shade: 0.1); try picture(copy, "iter-90/02-box.png", shade: 0.2)
            try text("\(copy)/log.md", "- **Platform locked** (owner, 2026-11-28).\n- **Old bay idea** (owner, 2026-11-27).\n")
        }
        try picture("main", "iter-50/01-old.png", shade: 0.3)
        try picture("session", "iter-90/_runs/tile.png", shade: 0.4)
        try text("session/gen-contents/iter-90/_notes.md", "# iter-90 notes — the platform (2026-11-28)\n\n**Decision (owner, 2026-11-28):** 01 is locked.\n")
        try text("main/gen-contents/iter-07/fake.png", "version https://git-lfs.github.com/spec/v1\n")
    }
    func board() throws -> Workspace { try Workspace.create(at: root.appendingPathComponent("b.\(Product.packageExtension)"), game: "Made up") }
}

@Suite struct Scanning {
    @Test func copiesAreMergedAndNothingIsCountedTwice() throws {
        let g = Game(); try g.standard()
        let plan = try Scanner.scan(g.sources)
        #expect(plan.iterations.map(\.id) == ["iter-90", "iter-50"])
        #expect(plan.pictureCount == 3); #expect(plan.placeholders == 1)
        #expect(plan.iterations[0].pictures[0].urls.count == 2)       // both places are remembered
        #expect(plan.iterations[0].title == "The platform"); #expect(plan.iterations[0].topic == "Platform")
        #expect(plan.decisions.count == 3)                           // the two identical logs count once
    }
    @Test func onlyPictureNamingAndLockedRecordsStartTicked() throws {
        let g = Game(); try g.standard()
        let plan = try Scanner.scan(g.sources)
        #expect(plan.decisions.filter(\.startsTicked).map(\.title).sorted() == ["Platform locked", "The platform"])
        #expect(plan.decisions.first { $0.title == "Old bay idea" }?.startsTicked == false)
    }
    @Test func aLaterReplacementFlagsTheEarlierRound() throws {
        let g = Game(); try g.standard()
        try g.picture("session", "iter-91/01-new.png", shade: 0.9)
        try g.text("session/gen-contents/iter-91/_notes.md", "# iter-91 notes — better\n\n**Decision (owner, 2026-11-29):** 01 is locked. It supersedes the tier sheet from iter-90.\n")
        let plan = try Scanner.scan(g.sources)
        #expect(plan.decisions.first { $0.iteration == "iter-90" && $0.sourceFile.hasPrefix("iter-90") }?.doubt?.contains("iter-91") == true)
    }
    @Test func scanningWritesNothing() throws {
        let g = Game(); try g.standard()
        func snapshot() -> [String] { (FileManager.default.enumerator(atPath: g.root.path)?.compactMap { $0 as? String } ?? []).sorted() }
        let before = snapshot(); _ = try Scanner.scan(g.sources); #expect(snapshot() == before)
    }
}

@Suite struct Applying {
    @Test func onlyTickedDecisionsAreSavedAndNamedPicturesTakeTheirStatus() throws {
        let g = Game(); try g.standard()
        let plan = try Scanner.scan(g.sources), ws = try g.board()
        let platform = try #require(plan.decisions.first { $0.title == "The platform" })
        let report = Importer.apply(plan, choice: ImportChoice(decisions: [platform.id: .locked]), to: ws)
        #expect(report.problems == []); #expect(report.pictures == 3); #expect(report.rounds == 2); #expect(report.decisions == 1)
        #expect(try ws.find(Query(type: .decision)).map(\.title) == ["The platform"])
        let locked = try ws.find(Query(type: .art, status: .locked))
        #expect(locked.map(\.title) == ["Cradle"])
        let d = try ws.item(platform.id)
        #expect(d["decidedOn"] == "2026-11-28"); #expect(d["source"]?.objectValue?["line"] == 3)
        #expect(d["decision"]?.objectValue?["role"] == "owner")
        #expect(try ws.check().isEmpty)
    }
    @Test func importingTwiceAddsNothing() throws {
        let g = Game(); try g.standard()
        let plan = try Scanner.scan(g.sources), ws = try g.board()
        let choice = ImportChoice(decisions: Dictionary(uniqueKeysWithValues: plan.decisions.map { ($0.id, $0.status) }))
        _ = Importer.apply(plan, choice: choice, to: ws)
        let before = try (ws.find().map { "\($0.id)@\($0.rev)" }.sorted(), ws.activity().count)
        let again = Importer.apply(plan, choice: choice, to: ws)
        #expect(again.problems == []); #expect(again.rounds == 0); #expect(again.decisions == 0)
        #expect(try ws.find().map { "\($0.id)@\($0.rev)" }.sorted() == before.0); #expect(try ws.activity().count == before.1)
    }
    @Test func olderRoundsCanBeLeftOut() throws {
        let g = Game(); try g.standard()
        let plan = try Scanner.scan(g.sources), ws = try g.board()
        let report = Importer.apply(plan, choice: ImportChoice(decisions: [:], includeIterationsBelow: false), to: ws)
        #expect(report.rounds == 1); #expect(report.pictures == 2)
    }
    @Test func branchNamesAndQuotedLinesAreReadable() {
        #expect(Scanner.readableLabel("claude/code-game-kickoff-981e1f") == "session: code game kickoff")
        #expect(Scanner.readableLabel("main") == "main copy"); #expect(Scanner.readableLabel(nil) == "detached copy")
        #expect(Text.quoted("- **Tower shape** (owner):") == "Tower shape (owner):")
        #expect(Text.quoted("## Step 7 decided — A") == "Step 7 decided — A")
    }
    @Test func fileNamesBecomeReadableTitles() {
        #expect(Importer.title(forFile: "03-washer-tiers--v2.png") == "Washer tiers v2")
        #expect(Importer.title(forFile: "N1-noon-sea.png") == "N1 noon sea")
        #expect(Importer.title(forFile: "07.png") == "07")
    }
}

@Suite struct KeepingUp {
    /// One game folder with a round and a decision log, imported with only the lock ticked.
    func made() throws -> (game: Game, board: Workspace) {
        let g = Game()
        try g.picture("game", "iter-90/01-cradle.png", shade: 0.1)
        try g.text("game/docs/direction-log.md", "- **Platform locked** (owner, 2026-11-28).\n")
        let ws = try Workspace.create(at: g.root.appendingPathComponent("b.\(Product.packageExtension)"), game: "Made up",
                                      sourceRoots: [g.root.appendingPathComponent("game").path])
        let plan = try Scanner.scan(Scanner.sources(forGame: g.root.appendingPathComponent("game")))
        _ = Importer.apply(plan, choice: ImportChoice(decisions: [plan.decisions[0].id: .locked]), to: ws)
        return (g, ws)
    }
    func art(_ ws: Workspace) throws -> [Record] { try ws.find(Query(includeArchived: true)).filter { $0.type == .art } }

    @Test func newRoundsAndPicturesArriveOnceAsCandidates() throws {
        let (g, ws) = try made()
        #expect(try Sync.run(ws, settle: 0).pictures.isEmpty)
        try g.picture("game", "iter-91/01-bucket.png", shade: 0.5)
        try g.picture("game", "iter-90/02-box.png", shade: 0.6)
        let report = try Sync.run(ws, settle: 0)
        #expect(report.pictures.map(\.name).sorted() == ["01-bucket.png", "02-box.png"]); #expect(report.rounds == 1)
        #expect(try ws.item("iter-90")["art"]?.arrayValue?.count == 2)
        #expect(try art(ws).allSatisfy { $0.status == .candidate })
        let again = try Sync.run(ws, settle: 0)
        #expect(again.pictures.isEmpty); #expect(again.rounds == 0); #expect(try art(ws).count == 3)
        #expect(try ws.check().isEmpty)
    }
    @Test func aDryRunWritesNothing() throws {
        let (g, ws) = try made()
        try g.picture("game", "iter-91/01-bucket.png", shade: 0.5)
        let report = try Sync.run(ws, write: false, settle: 0)
        #expect(report.pictures.count == 1); #expect(report.rounds == 1); #expect(try art(ws).count == 1)
    }
    @Test func aFileStillBeingWrittenWaits() throws {
        let (g, ws) = try made()
        _ = try Sync.run(ws, settle: 0)        // the pictures already there are now remembered
        try g.picture("game", "iter-91/01-bucket.png", shade: 0.5)
        let early = try Sync.run(ws, settle: 60)
        #expect(early.pictures.isEmpty); #expect(early.waiting == 1)
        #expect(try Sync.run(ws, settle: 0).pictures.count == 1)
    }
    @Test func whatTheOwnerPutAwayDoesNotComeBack() throws {
        let (_, ws) = try made()
        let first = try #require(try art(ws).first)
        try ws.archive(first.id, rev: first.rev, by: .owner)
        #expect(try Sync.run(ws, settle: 0).pictures.isEmpty); #expect(try art(ws).count == 1)
    }
    @Test func aNewDecisionWaitsForTheOwnerAndIsAskedOnce() throws {
        let (g, ws) = try made()
        try g.text("game/docs/direction-log.md", "- **Platform locked** (owner, 2026-11-28).\n- **Bucket locked** (owner, 2026-12-30).\n")
        let report = try Sync.run(ws, settle: 0)
        #expect(report.review.decisions.map(\.title) == ["Bucket locked"])
        #expect(try ws.find(Query(includeArchived: true)).filter { $0.type == .decision }.count == 1)
        #expect(try Sync.run(ws, settle: 0).review.decisions.count == 1)        // still waiting
        #expect(try Sync.decide(report.review, ticked: [:], in: ws).decisions == 0)
        #expect(try Sync.run(ws, settle: 0).review.decisions.isEmpty)
    }
    @Test func aTickedDecisionIsRecorded() throws {
        let (g, ws) = try made()
        try g.text("game/docs/direction-log.md", "- **Platform locked** (owner, 2026-11-28).\n- **Bucket locked** (owner, 2026-12-30).\n")
        let review = try Sync.run(ws, settle: 0).review
        #expect(try Sync.decide(review, ticked: [review.decisions[0].id: .chosen], in: ws).decisions == 1)
        #expect(try ws.find(Query(includeArchived: true)).filter { $0.type == .decision }.count == 2)
    }
}
