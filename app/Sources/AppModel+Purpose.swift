import BoardCore
import SwiftUI

/// What the little name box is for.
struct PurposeNaming: Identifiable, Equatable {
    enum Kind: Equatable { case newApproach(job: String, part: String), approach(String), job(String) }
    let kind: Kind
    let current: String
    var id: String { "\(kind)" }
}

/// Which rows of the tree are lit.
struct PurposePath {
    var jobs: [String] = []
    var job: String?
    var parts: [String] = []
    var part: String?
    var approaches: [Record] = []
    var approach: Record?
}

extension AppModel {
    // MARK: where you are

    /// The lit path: what you picked, else the first of each row. A topic in the sidebar narrows the parts.
    var purposePath: PurposePath {
        var p = PurposePath()
        p.jobs = purposes.jobs.filter { job in topic == nil || purposes.parts(of: job).contains(topic!) }
        p.job = purposeJob.flatMap { p.jobs.contains($0) ? $0 : nil } ?? p.jobs.first
        guard let job = p.job else { return p }
        p.parts = purposes.parts(of: job).filter { topic == nil || $0 == topic }
        p.part = purposePart.flatMap { p.parts.contains($0) ? $0 : nil } ?? p.parts.first
        guard let part = p.part else { return p }
        p.approaches = purposes.approaches(job: job, part: part)
        p.approach = p.approaches.first { $0.id == purposeApproach } ?? p.approaches.first
        return p
    }

    func pickJob(_ job: String) { purposeShowsUnsorted = false; purposeJob = job; purposeApproach = nil }
    func pickPart(_ part: String) { purposeShowsUnsorted = false; purposeJob = purposePath.job; purposePart = part; purposeApproach = nil }
    func pickApproach(_ approach: Record) {
        purposeShowsUnsorted = false
        purposeJob = PurposeTree.job(approach); purposePart = PurposeTree.part(approach); purposeApproach = approach.id
    }

    /// From a picture up to its path.
    func openPurpose(_ approach: Record) {
        search = ""; lookAlikeOf = nil; openRound = nil
        if let t = topic, t != PurposeTree.part(approach) { sidebar = .everything }
        kind = .purpose
        pickApproach(approach)
    }

    // MARK: other ways on from a picture

    func showRound(of art: Record) {
        guard let round = library.round(of: art.id), library.all[round] != nil else { return }
        kind = .library; lookAlikeOf = nil; openRound = round
    }

    func showLookAlikes(of art: Record) {
        kind = .library; openRound = nil; lookAlikeOf = art.id; selection = art.id
        if sidebar == .needsYou { sidebar = .everything; lookAlikeOf = art.id }
    }

    /// Looks at every picture not looked at yet, a few at a time, away from the screen's work.
    func prepareLooks() async {
        guard let ws = workspace else { return }
        let missing = library.pictureRecords.filter { looks[$0.id] == nil }.compactMap { r in ws.thumbnailURL(of: r).map { (r.id, $0) } }
        guard !missing.isEmpty else { return }
        let found = await Task.detached(priority: .userInitiated) { () -> [(String, PictureLook)] in
            await withTaskGroup(of: [(String, PictureLook)].self) { group in
                let width = max(ProcessInfo.processInfo.activeProcessorCount / 2, 2)
                for start in 0..<width {
                    group.addTask {
                        stride(from: start, to: missing.count, by: width).compactMap { i in PictureLook(contentsOf: missing[i].1).map { (missing[i].0, $0) } }
                    }
                }
                return await group.reduce(into: []) { $0 += $1 }
            }
        }.value
        for (id, look) in found { looks[id] = look }
        looksReady += 1
    }

    // MARK: correcting the sorting (your own changes, all undoable)

    private func purposeChanged(_ written: [Record], name: String, jobs: Bool = false) {
        guard let ws = workspace else { return }
        rememberChange(written.map { (path: "purposes/\($0.id).json", rev: $0.rev) }, name: name, undo: canvasUndo)
        purposes = PurposeTree(ws.purposes(), jobOrder: (try? ws.settings().jobs) ?? [], library: library)
        reload()
    }

    /// Moves a picture, with its other versions, to another approach. With `keep`, it stays where it was as well.
    func putPicture(_ art: Record, in approachID: String, from: String? = nil, keep: Bool = false) {
        guard let ws = workspace else { return }
        let ids = library.versions(of: art).map(\.id)
        var written: [Record] = []
        let ok = attempt {
            if let r = try ws.setPictures(approachID, add: ids, by: .owner) { written.append(r) }
            if !keep {
                let sources = from.map { [$0] } ?? purposes.paths(containing: art).map(\.id)
                for source in sources where source != approachID {
                    if let r = try ws.setPictures(source, remove: ids, by: .owner) { written.append(r) }
                }
            }
        }
        if !written.isEmpty { purposeChanged(written, name: keep ? "Add to Approach" : "Move Picture") }
        if ok, let target = purposes.approaches.first(where: { $0.id == approachID }) {
            show(Notice(id: "moved-\(art.id)-\(target.rev)", title: "“\(art.title)” \(keep ? "is also in" : "moved to") \(target.title)", detail: "⌘Z takes it back", item: nil, undo: nil))
        }
    }

    func takeOut(_ art: Record, of approachID: String) {
        guard let ws = workspace else { return }
        var written: Record?
        attempt { written = try ws.setPictures(approachID, remove: library.versions(of: art).map(\.id), by: .owner) }
        if let written { purposeChanged([written], name: "Take Out of Approach") }
    }

    private func changeApproach(_ id: String, set: Fields, name: String, action: String = "edit approach") {
        guard let ws = workspace else { return }
        var written: Record?
        attempt { written = try ws.updatePurpose(id, rev: try ws.purpose(id).rev, set: set, by: .owner, action: action) }
        if let written { purposeChanged([written], name: name) }
    }

    func confirm(_ approach: Record, _ yes: Bool = true) {
        changeApproach(approach.id, set: ["status": .string(yes ? "chosen" : "candidate")], name: yes ? "Confirm Approach" : "Unconfirm Approach",
                       action: yes ? "confirm approach" : "edit approach")
    }

    func move(_ approach: Record, toJob job: String) {
        changeApproach(approach.id, set: ["job": .string(job)], name: "Move Approach")
        purposeJob = job; purposeApproach = approach.id
    }

    func putAway(_ approach: Record) {
        changeApproach(approach.id, set: ["archived": true], name: "Put Away Approach", action: "archive approach")
    }

    func finishNaming(_ naming: PurposeNaming, _ text: String) {
        purposeNaming = nil
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != naming.current, let ws = workspace else { return }
        switch naming.kind {
        case .newApproach(let job, let part):
            var written: Record?
            attempt { written = try ws.addPurpose(name, job: job, topic: part, by: .owner) }
            if let written { purposeChanged([written], name: "New Approach"); pickApproach(written) }
        case .approach(let id):
            changeApproach(id, set: ["title": .string(name)], name: "Rename Approach")
        case .job(let old):
            var written: [Record] = []
            attempt {
                // The old name stays listed beside the new one, so undoing keeps the order.
                var order = purposes.jobs.filter { $0 != name }
                if let i = order.firstIndex(of: old) { order.insert(name, at: i) } else { order.append(name) }
                try ws.setJobs(order)
                for approach in purposes.approaches where PurposeTree.job(approach) == old {
                    written.append(try ws.updatePurpose(approach.id, rev: approach.rev, set: ["job": .string(name)], by: .owner))
                }
            }
            if !written.isEmpty { purposeChanged(written, name: "Rename Job"); purposeJob = name }
        }
    }
}
