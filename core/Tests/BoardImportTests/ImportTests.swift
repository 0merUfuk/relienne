import AVFoundation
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

@Suite struct ModelsAndVideos {
    /// Stands in for Blender: copies a picture to wherever the still was asked for; fails for a file named "broken".
    func fakeBlender(_ g: Game) throws -> Blender {
        try g.picture("tools", "iter-01/still.png", shade: 0.8)
        let script = g.root.appendingPathComponent("blender.sh")
        try Data("#!/bin/sh\nfor out; do :; done\ncase \"$*\" in *broken*) exit 1;; esac\ncp \"\(g.root.path)/tools/gen-contents/iter-01/still.png\" \"$out\"\n".utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        return Blender(tool: script)
    }
    func made() throws -> (game: Game, board: Workspace) {
        let g = Game()
        try g.picture("game", "iter-90/01-cradle.png", shade: 0.1)
        let ws = try Workspace.create(at: g.root.appendingPathComponent("b.\(Product.packageExtension)"), game: "Made up",
                                      sourceRoots: [g.root.appendingPathComponent("game").path])
        return (g, ws)
    }

    @Test func oneCardPerModelWhateverFormatsItWasSavedIn() {
        let files = ["a.fbx", "a.blend", "a.glb", "b.fbx", "b.blend", "c.png", "c.glb", "notes.md", "a.blend1"].map { URL(fileURLWithPath: "/r/\($0)") }
        #expect(Scanner.roundFiles(files).map(\.lastPathComponent) == ["a.glb", "b.blend", "c.glb", "c.png"])
    }
    @Test func modelsArriveAFewAtATimeNewestRoundFirst() throws {
        let (g, ws) = try made()
        let blender = try fakeBlender(g)
        for (round, name) in [(90, "01-old"), (91, "01-new"), (91, "02-new")] { try g.text("game/gen-contents/iter-\(round)/\(name).glb", "model \(round) \(name)") }
        let first = try Sync.run(ws, settle: 0, blender: blender, models: 2)
        #expect(first.pictures.filter { $0.media == .model }.map(\.round) == ["iter-91", "iter-91"]); #expect(first.modelsLeft == 1)
        let second = try Sync.run(ws, settle: 0, blender: blender, models: 2)
        #expect(second.pictures.map(\.name) == ["01-old.glb"]); #expect(second.modelsLeft == 0)
        let art = try ws.find(Query(includeArchived: true)).filter { $0.type == .art }
        #expect(art.filter { Media.of($0) == .model }.count == 3)
        #expect(try ws.item("iter-90")["art"]?.arrayValue?.count == 2)
        #expect(art.allSatisfy { ws.thumbnailURL(of: $0).map { FileManager.default.fileExists(atPath: $0.path) } == true })
        #expect(try ws.check().isEmpty)
    }
    @Test func aModelThatCannotBeDrawnIsNotTriedForever() throws {
        let (g, ws) = try made()
        let blender = try fakeBlender(g)
        try g.text("game/gen-contents/iter-90/broken.glb", "nothing to draw")
        #expect(try Sync.run(ws, settle: 0, blender: blender).problems.count == 1)
        let again = try Sync.run(ws, settle: 0, blender: blender)
        #expect(again.problems.isEmpty); #expect(again.modelsLeft == 0)
    }
    @Test func theFirstImportLeavesModelsToFollow() throws {
        let (g, ws) = try made()
        try g.text("game/gen-contents/iter-91/01-new.glb", "a model")
        let plan = try Scanner.scan(Scanner.sources(forGame: g.root.appendingPathComponent("game")))
        #expect(Importer.apply(plan, choice: ImportChoice(decisions: [:]), to: ws).pictures == 1)
        let report = try Sync.run(ws, settle: 0, blender: try fakeBlender(g))
        #expect(report.pictures.map(\.name) == ["01-new.glb"]); #expect(report.rounds == 1)
    }
    @Test func aVideoGetsAStillAndItsLength() async throws {
        let (g, ws) = try made()
        let file = g.root.appendingPathComponent("game/gen-contents/iter-90/clip.mp4")
        try await film(to: file, seconds: 2)
        let report = try Sync.run(ws, settle: 0, blender: nil)
        #expect(report.pictures.map(\.name).sorted() == ["01-cradle.png", "clip.mp4"]); #expect(report.problems.isEmpty)
        let clip = try #require(try ws.find(Query(includeArchived: true)).first { Media.of($0) == .video })
        #expect(Media.seconds(of: clip) == 2); #expect(clip["files"]?.arrayValue?.first?.objectValue?["width"]?.intValue == 64)
    }

    private func film(to url: URL, seconds: Int) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64])
        writer.add(input)
        #expect(writer.startWriting()); writer.startSession(atSourceTime: .zero)
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_32BGRA, nil, &buffer)
        for frame in 0..<(seconds * 10) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            #expect(adaptor.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10)))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(seconds), timescale: 1))
        await writer.finishWriting()
    }
}

/// Line shapes copied from the real round notes.
@Suite struct WhatARoundSays {
    @Test func dateSessionCostAndModel() {
        let d = RoundDetails.parse(notes: "# iter-125 notes\n\n**Date:** 2026-12-01. **Session:** batch A2 (arms worker). **Owner's go-ahead:** \"Yes, B\".\n\n**Cost:** 12 images × $0.03 = $0.36.\n\n**Comparison page:** https://claude.ai/artifact/VS3aqtv8QmvSKpEhB3rNzQ",
                                   prompt: "# iter-125 prompts\n- **Model:** `bytedance/seedream/v5.5/edit`, 2 images per prompt.\n- **Inputs:** `_inputs/a.png`")
        #expect(d.date == "2026-12-01"); #expect(d.madeBy == "batch A2 (arms worker)"); #expect(d.cost == "12 images × $0.03 = $0.36")
        #expect(d.model == "bytedance/seedream/v5.5/edit"); #expect(d.page?.absoluteString == "https://claude.ai/artifact/VS3aqtv8QmvSKpEhB3rNzQ")
        #expect(d.notes?.hasPrefix("Date: 2026-12-01.") == true)
    }
    @Test func aMethodLineStandsInWhenNoModelIsWritten() {
        let d = RoundDetails.parse(notes: "**Method:** Seedream 5.5 Edit, 14 images, about $0.42. The running main total is about $5.75 of $95.", prompt: nil)
        #expect(d.model == nil); #expect(d.method == "Seedream 5.5 Edit, 14 images, about $0.42"); #expect(d.cost == "about $0.42")
    }
    @Test func aModelFileIsNotAGenerator() {
        let d = RoundDetails.parse(notes: "- **Model:** `01-arm-3d.glb`, from Tripo multi-view.", prompt: "Endpoint: `tripo3d/h3.1/text-to-3d`")
        #expect(d.model == "tripo3d/h3.1/text-to-3d")
    }
    @Test func nothingWrittenStaysEmpty() {
        let d = RoundDetails.parse(notes: nil, prompt: nil)
        #expect(d.date == nil && d.madeBy == nil && d.model == nil && d.cost == nil && d.page == nil && d.notes == nil)
    }
}

@Suite struct GameChoices {
    func made() throws -> (game: Game, board: Workspace) {
        let g = Game()
        try g.picture("game", "iter-90/01-cradle.png", shade: 0.1)
        let ws = try Workspace.create(at: g.root.appendingPathComponent("b.\(Product.packageExtension)"), game: "Made up",
                                      sourceRoots: [g.root.appendingPathComponent("game").path])
        return (g, ws)
    }
    @Test func aPausedGameIsLeftAlone() throws {
        let (_, ws) = try made()
        try ws.changeSettings(by: .owner) { $0.watching = false }
        let report = try Sync.run(ws, settle: 0)
        #expect(report.pictures.isEmpty); #expect(report.folders.isEmpty)
        try ws.changeSettings(by: .owner) { $0.watching = true }
        #expect(try Sync.run(ws, settle: 0).pictures.count == 1)
    }
    @Test func onlyTheOwnerChangesThem() throws {
        let (_, ws) = try made()
        #expect(throws: CoreError.self) { try ws.changeSettings(by: .session("x")) { $0.watching = false } }
        #expect(try ws.settings().watching)
    }
    @Test func lockingWithoutCopiesStillPassesTheCheckAndTurningThemBackOnMakesThem() throws {
        let (_, ws) = try made()
        _ = try Sync.run(ws, settle: 0)
        try ws.changeSettings(by: .owner) { $0.keepLocked = false }
        let art = try #require(try ws.find(Query()).first { $0.type == .art })
        try ws.setStatus(art.id, rev: art.rev, to: .locked, by: .owner)
        let keep = ws.url.appendingPathComponent("keep")
        #expect(try FileManager.default.contentsOfDirectory(atPath: keep.path).isEmpty); #expect(try ws.check().isEmpty)
        try ws.changeSettings(by: .owner) { $0.keepLocked = true }
        #expect(!(try ws.check().isEmpty))
        #expect(ws.keepEveryLockedOriginal().isEmpty); #expect(try ws.check().isEmpty)
    }
    @Test func goingThroughOldFilesOffersWhatWasPassedOver() throws {
        let (g, ws) = try made()
        try g.text("game/docs/direction-log.md", "- **Bucket locked** (owner, 2099-01-01).\n")
        let review = try Sync.run(ws, settle: 0).review
        _ = try Sync.decide(review, ticked: [:], in: ws)
        #expect(try Sync.run(ws, settle: 0).review.decisions.isEmpty)
        #expect(try Sync.run(ws, write: false, settle: 0, everything: true).review.decisions.map(\.title) == ["Bucket locked"])
    }
    @Test func sessionNotesNewestFirst() {
        let text = "# Notes\n- not dated\n- 2026-12-01 lead: **one**\n- 2026-12-07 ui: two\n- 2026-12-07 ui: `three`\n"
        #expect(SessionNotes.parse(text, limit: 2).map(\.text) == ["ui: three", "ui: two"])
    }
    @Test func syncStatusTracksTimestampPendingModelsAndGroupDecisions() throws {
        let (g, ws) = try made()
        try g.text("game/gen-contents/iter-91/01-prop.glb", "model data")
        try g.text("game/docs/direction-log.md", "- **Winter plan: approved** (owner, 2099-01-01).\n- **New cars: approved** (owner, 2099-01-02).\n")
        let report = try Sync.run(ws, settle: 0, blender: nil, models: 0)
        #expect(report.modelsLeft == 1)
        #expect(report.review.decisions.count == 2)
        let status = Sync.status(ws)
        #expect(status.lastSyncedAt != nil)
        #expect(!status.fromFileDate)
        #expect(status.pending?.models == 1)
        #expect(status.pending?.decisions == 2)
        #expect(status.pending?.decisionItems.contains(where: { $0.title.contains("Winter") }) == true)

        // Confirming just one decision removes only that one from pending and seen keeps the other open.
        let winter = try #require(report.review.decisions.first { $0.title.contains("Winter") })
        _ = try Sync.decide([winter], ticked: [winter.id: .chosen], in: ws)
        let after = Sync.status(ws)
        #expect(after.pending?.decisions == 1)
        #expect(try Sync.run(ws, write: false, settle: 0).review.decisions.map(\.title) == ["New cars: approved"])
    }
    @Test func likelyDuplicateDecisionsAreGroupedWithBestFirst() throws {
        let d1 = DecisionPlan(id: "d1", title: "The climb into winter, the lead's proposal from the owner's ideas", status: .chosen, date: "2026-12-25", quote: nil, page: nil, iteration: "iter-168", topic: "Environment", picks: [], sourceFile: "direction-log.md", sourceLine: 848, text: "proposal", doubt: "not strict")
        let d2 = DecisionPlan(id: "d2", title: "The climb into winter: approved", status: .chosen, date: "2026-12-25", quote: "Yes, like this", page: nil, iteration: "iter-168", topic: "Environment", picks: [], sourceFile: "direction-log.md", sourceLine: 849, text: "approved", doubt: nil)
        let d3 = DecisionPlan(id: "d3", title: "Bucket shape locked", status: .locked, date: "2026-12-28", quote: "Lock it", page: nil, iteration: "iter-170", topic: "Tools", picks: [], sourceFile: "direction-log.md", sourceLine: 860, text: "bucket", doubt: nil)
        let d4 = DecisionPlan(id: "d4", title: "Same picture variant A", status: .chosen, date: "2026-12-20", quote: nil, page: nil, iteration: nil, topic: "Tower", picks: ["fp-1"], sourceFile: "a.md", sourceLine: 1, text: "a", doubt: nil)
        let d5 = DecisionPlan(id: "d5", title: "Totally different label", status: .locked, date: "2026-12-21", quote: nil, page: nil, iteration: nil, topic: "Tower", picks: ["fp-1"], sourceFile: "b.md", sourceLine: 1, text: "b", doubt: nil)

        let groups = DecisionGrouping.group([d1, d2, d3, d4, d5])
        let dups = groups.filter(\.isLikelyDuplicate)
        #expect(dups.count == 2)
        let winterGroup = try #require(dups.first { $0.decisions.contains { $0.id == "d2" } })
        #expect(winterGroup.decisions.map(\.id) == ["d2", "d1"])
        let picGroup = try #require(dups.first { $0.reason == "Same pictures" })
        #expect(picGroup.decisions.map(\.id) == ["d5", "d4"])
        let singles = groups.filter { !$0.isLikelyDuplicate }
        #expect(singles.map(\.label) == ["Tools"])
    }
}
