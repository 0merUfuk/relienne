import CoreGraphics
import Foundation
import Testing
@testable import BoardCore

private func art(_ id: String, _ title: String, round: String = "iter-01", status: Status = .candidate, topic: String = "Tools") -> Record {
    Record(["id": .string(id), "type": "art", "title": .string(title), "topic": .string(topic), "status": .string(status.rawValue), "iteration": .string(round),
            "files": [.object(["name": .string(title.replacingOccurrences(of: " ", with: "_") + ".png")])]])
}

@Suite struct SearchTests {
    let library = Library([
        art("a", "Bucket side"), art("b", "Bucket side v2"), art("c", "Bucket side", round: "iter-02"),
        art("d", "Bucket texture 1"), art("e", "Squeegee rest", status: .locked), art("f", "Material library"),
    ])

    @Test func findsUnchosenPicturesWithWordsInAnyOrder() {
        #expect(library.results(search: "bucket").pictures.count == 2)
        #expect(library.results(search: "side BUCKET").pictures.map(\.id) == ["c", "b"])
        #expect(library.results(search: "side squeegee").isEmpty)
        #expect(library.results(search: "  ").isEmpty)
    }

    @Test func oneEntryPerPictureAndTheNewestVersionShows() {
        let first = library.results(search: "bucket iter-01").pictures
        #expect(first.map(\.id) == ["b"])
        #expect(first[0].versions.map(\.id) == ["b", "a"])
    }

    @Test func aPreviewCopyIsNotASecondPicture() {
        let l = Library([art("a", "Sponge side"), art("b", "Sponge side preview"), art("c", "Sponge side v2 preview"), art("d", "Preview"), art("e", "Preview", round: "iter-09")])
        #expect(l.results(search: "sponge").pictures.map(\.id) == ["c"])
        #expect(l.versions(of: l.all["a"]!).map(\.id) == ["c", "a", "b"])
        #expect(l.results(search: "preview").pictures.count == 3)
    }

    @Test func aRoundsNameFindsPicturesThatSayNothingThemselves() {
        let l = Library([art("a", "Preview", round: "iter-55"), art("b", "Flashlight sketch"),
                         Record(["id": "iter-55", "type": "iteration", "title": "A16 flashlight generation", "iteration": "iter-55"])])
        let found = l.results(search: "flashlight")
        #expect(found.pictures.map(\.id) == ["b"])
        #expect(found.fromRounds.map(\.id) == ["a"])
        #expect(found.count == 2)
    }

    @Test func textureFilesAreSetAsideUnlessAskedFor() {
        #expect(library.results(search: "bucket").textures.map(\.id) == ["d"])
        #expect(library.results(search: "texture").pictures.map(\.id) == ["d"])
        #expect(!Search.isTexture(art("f", "Material library")))
        #expect(Search.isTexture(art("g", "P1 BaseColor")))
    }

    @Test func decidedOnesComeOnTheirOwn() {
        let results = library.results(search: "squeegee")
        #expect(results.decided.map(\.id) == ["e"])
        #expect(results.pictures.isEmpty)
    }

    @Test func looksPutTheSimilarColourFirst() {
        func picture(_ red: CGFloat, _ blue: CGFloat) -> PictureLook {
            let c = CGContext(data: nil, width: 64, height: 36, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.setFillColor(CGColor(srgbRed: red, green: 0.2, blue: blue, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 64, height: 36))
            return PictureLook(c.makeImage()!)!
        }
        let looks = ["a": picture(0.9, 0.1), "b": picture(0.9, 0.1), "c": picture(0.1, 0.9), "e": picture(0.85, 0.15)]
        let near = library.lookAlikes(of: library.all["a"]!, looks: looks)
        // "b" is another version of "a", so it isn't offered.
        #expect(near.map(\.id) == ["e", "c"])
    }
}

@Suite struct PurposeTests {
    func board() throws -> (Workspace, [String]) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("purpose-\(UUID().uuidString)")
        let ws = try Workspace.create(at: folder.appendingPathComponent("t.gamecanvas"), game: "T")
        var ids: [String] = []
        for title in ["Squeegee", "Bucket", "Bucket v2", "Spare"] {
            ids.append(try ws.addItem(.art, title: title, fields: ["status": "candidate", "iteration": "iter-01"], by: .owner).id)
        }
        return (ws, ids)
    }
    func tree(_ ws: Workspace) throws -> PurposeTree {
        PurposeTree(ws.purposes(), jobOrder: try ws.settings().jobs, library: Library(try ws.find(Query(includeArchived: true))))
    }

    @Test func walksDownAndBackUp() throws {
        let (ws, ids) = try board()
        try ws.addPurpose("Pull it dry", job: "Work", topic: "Tools", art: [ids[0]], by: .session("s"))
        let wet = try ws.addPurpose("Wet it", job: "Work", topic: "Tools", art: [ids[1]], by: .session("s"))
        try ws.addPurpose("Bigger gear", job: "Progress", topic: "Tools", by: .session("s"))
        try ws.setJobs(["Progress", "Work"])
        let t = try tree(ws)
        #expect(t.jobs == ["Progress", "Work"])
        #expect(t.parts(of: "Work") == ["Tools"])
        #expect(t.approaches(job: "Work", part: "Tools").map(\.title) == ["Pull it dry", "Wet it"])
        // Another version of a sorted picture counts as sorted, and leads back up to the same path.
        #expect(t.unsorted().map(\.main.title) == ["Spare"])
        let library = Library(try ws.find())
        #expect(t.paths(containing: library.all[ids[2]]!).map(\.id) == [wet.id])
        #expect(try ws.check().isEmpty)
    }

    @Test func onlyTheOwnerConfirms() throws {
        let (ws, ids) = try board()
        let p = try ws.addPurpose("Wet it", job: "Work", art: [ids[0]], by: .session("s"))
        #expect(p.status == .candidate)
        #expect(throws: CoreError.self) { try ws.updatePurpose(p.id, rev: p.rev, set: ["status": "chosen"], by: .session("s")) }
        let confirmed = try ws.updatePurpose(p.id, rev: p.rev, set: ["status": "chosen"], by: .owner)
        #expect(confirmed["decision"]?.objectValue?["role"]?.stringValue == "owner")
        // A session can't quietly change what was confirmed.
        #expect(throws: CoreError.self) { try ws.setPictures(p.id, add: [ids[1]], by: .session("s")) }
        #expect(try ws.setPictures(p.id, add: [ids[1]], by: .session("s"), ownerSaid: "yes, add it") != nil)
    }

    @Test func undoPutsAPictureBack() throws {
        let (ws, ids) = try board()
        let p = try ws.addPurpose("Wet it", job: "Work", art: [ids[0]], by: .owner)
        let changed = try #require(try ws.setPictures(p.id, remove: [ids[0]], by: .owner))
        let entry = try #require(ws.entryID(path: "purposes/\(p.id).json", rev: changed.rev))
        try ws.undo(entry, by: .owner)
        #expect(Library.artIDs(try ws.purpose(p.id)) == [ids[0]])
        #expect(try ws.check().isEmpty)
    }

    @Test func refusesSomethingThatIsNotAPicture() throws {
        let (ws, _) = try board()
        let note = try ws.addItem(.note, title: "hello", by: .owner)
        #expect(throws: CoreError.self) { try ws.addPurpose("x", job: "y", art: [note.id], by: .owner) }
        #expect(throws: (any Error).self) { try ws.addPurpose("x", job: "y", art: ["nothing-here"], by: .owner) }
    }
}
