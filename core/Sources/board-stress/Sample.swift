// A small real board, made only through the core, to look at on disk. Game files are read, never changed.
//   swift run board-stress sample <new-board-folder> <path to gen-contents>
import BoardCore
import Foundation

func makeSample(at board: URL, genContents: URL) throws {
    let ws = try Workspace.create(at: board, game: "Skyscraper Cleaners", sourceRoots: [genContents.deletingLastPathComponent().path])
    let me = Actor.session("canvas-sample")
    func picture(_ path: String, _ title: String, _ topic: String) throws -> Record {
        try ws.addArt(genContents.appendingPathComponent(path), title: title, topic: topic, iteration: String(path.split(separator: "/")[0]), by: me)
    }
    func decision(_ title: String, art: [Record], iteration: String) throws -> Record {
        try ws.addItem(.decision, title: title, fields: ["topic": "Environment", "status": "candidate", "iteration": .string(iteration),
                                                        "art": .array(art.map { .string($0.id) })], by: me)
    }
    // The four light sets, with the owner's real words from 2026-11-29.
    let sets: [(String, String, [String])] = [
        ("Morning light", "iter-100", ["iter-100/P1-sea-half--v2.png", "iter-100/P2-city-half--v2.png"]),
        ("Noon light", "iter-101", ["iter-101/N1-noon-sea.png", "iter-101/N2-noon-city--v2.png"]),
        ("Late-afternoon light", "iter-101", ["iter-101/L1-lateafternoon-sea.png", "iter-101/L2-lateafternoon-city.png"]),
        ("Sunset light", "iter-101", ["iter-101/S1-sunset-sea.png", "iter-101/S2-sunset-city.png"]),
    ]
    var lights: [Record] = []
    for (title, iteration, files) in sets {
        let art = try files.enumerated().map { try picture($1, "\(title), \($0 == 0 ? "sea half" : "city half")", "Environment") }
        let d = try decision(title, art: art, iteration: iteration)
        lights.append(try ws.setStatus(d.id, rev: d.rev, to: .locked, by: me, ownerSaid: "Yes, lock them",
                                       page: "https://claude.ai/artifact/M5d5Z6njWpf9xvgP4JcZ4A"))
    }
    for (title, file) in [("Dense downtown around the tower", "iter-95/E1-setting-downtown.png"), ("Sea on one side, hazy city on the others", "iter-95/H2-horizon-sea.png")] {
        let d = try decision(title, art: [try picture(file, title, "Environment")], iteration: "iter-95")
        try ws.setStatus(d.id, rev: d.rev, to: .chosen, by: me)
    }
    _ = try picture("iter-96/T4-night.png", "Night", "Environment")     // shown as an option, never chosen
    try ws.createBoard("look", title: "Look", by: me)
    try ws.addFrame(on: "look", title: "Times of day", x: 40, y: 40, width: 1120, height: 260, by: me)
    for (i, light) in lights.enumerated() { try ws.place(light.id, on: "look", x: 60 + Double(i) * 275, y: 100, width: 240, by: me) }
    for later in lights.dropFirst() { try ws.link(later.id, lights[0].id, label: "built from", by: me) }
}
