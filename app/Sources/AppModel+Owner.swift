import AppKit
import BoardCore
import SwiftUI
import UniformTypeIdentifiers

struct UnlockRequest: Equatable, Identifiable {
    let record: Record
    let to: Status
    var id: String { record.id }
}

/// What came of adding some files.
struct AddedPictures: Sendable {
    var added: [Record] = []
    var alreadyThere = 0
    var notPictures = 0
    var problems: [String] = []
}

extension AppModel {
    // MARK: undo for your own changes

    /// The activity entries behind changes you just made, so Edit ▸ Undo (and Redo) can take them back.
    struct Change { let entry: String; let path: String }

    func rememberChange(_ written: [(path: String, rev: Int)], name: String, undo: UndoManager?) {
        guard let undo, let ws = workspace else { return }
        let changes = written.compactMap { w in ws.entryID(path: w.path, rev: w.rev).map { Change(entry: $0, path: w.path) } }
        if !changes.isEmpty { registerUndo(of: changes, name: name, undo: undo) }
    }

    /// Takes the changes back, newest first; what it registers in turn is the Redo.
    private func registerUndo(of changes: [Change], name: String, undo: UndoManager) {
        undo.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                guard let ws = model.workspace else { return }
                var undone: [Change] = []
                for change in changes.reversed() {
                    var record: Record?
                    guard model.attempt({ record = try ws.undo(change.entry, by: .owner) }), let record,
                          let entry = ws.entryID(path: change.path, rev: record.rev) else { break }
                    undone.insert(Change(entry: entry, path: change.path), at: 0)
                }
                model.readAgain(changes.compactMap { Ref(path: $0.path) }.filter { $0.kind == .item }.map(\.id))
                model.reload()
                if !undone.isEmpty { model.registerUndo(of: undone, name: name, undo: undo) }
            }
        }
        undo.setActionName(name)
    }

    // MARK: adding pictures

    func chooseAndAddPictures(undo: UndoManager?) {
        let panel = NSOpenPanel()
        panel.title = "Add Pictures"
        panel.message = "They arrive as candidates. The originals stay where they are."
        panel.allowsMultipleSelection = true; panel.canChooseFiles = true; panel.canChooseDirectories = true
        panel.allowedContentTypes = [.image, .movie] + Media.modelTypes.compactMap { UTType(filenameExtension: $0) }
        if panel.runModal() == .OK { addPictures(panel.urls, undo: undo) }
    }

    /// Pictures from files or folders (a folder adds the pictures at its top). Nothing is moved or copied; each gets a saved preview.
    func addPictures(_ urls: [URL], undo: UndoManager?) {
        guard let ws = workspace, !urls.isEmpty else { return }
        let known = Set(library.all.keys)
        notice = Notice(id: "adding", title: "Adding pictures…", detail: "Making a saved preview of each one", item: nil, undo: nil)
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> AddedPictures in
                var out = AddedPictures()
                var files: [URL] = []
                for url in urls {
                    var isFolder: ObjCBool = false
                    guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) else { continue }
                    if isFolder.boolValue {
                        files += ((try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [])
                            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
                    } else { files.append(url) }
                }
                for file in files.prefix(500) {
                    let isImage = UTType(filenameExtension: file.pathExtension)?.conforms(to: .image) ?? false
                    guard isImage || [.video, .model].contains(Media(fileExtension: file.pathExtension)) else { out.notPictures += 1; continue }
                    do {
                        let record = try ws.addArt(file, by: .owner)
                        if known.contains(record.id) { out.alreadyThere += 1 } else { out.added.append(record) }
                    } catch { out.problems.append("\(file.lastPathComponent): \(error)") }
                }
                return out
            }.value
            finishAdding(result, undo: undo)
        }
    }

    private func finishAdding(_ r: AddedPictures, undo: UndoManager?) {
        notice = nil
        readAgain(r.added.map(\.id))
        fresh.formUnion(r.added.map(\.id))
        let group = r.added.map { (path: "items/\($0.id).json", rev: $0.rev) }
        undo?.beginUndoGrouping()
        rememberChange(group, name: r.added.count == 1 ? "Add Picture" : "Add Pictures", undo: undo)
        // On a canvas they land there too, so you can arrange them straight away.
        if kind == .canvas, boardID != nil, let first = r.added.first {
            for record in r.added { place(record.id, near: centreSpot, undo: undo) }
            select(first.id)
        }
        undo?.endUndoGrouping()
        var parts: [String] = []
        if r.alreadyThere > 0 { parts.append("\(r.alreadyThere) already on the board") }
        if r.notPictures > 0 { parts.append("\(r.notPictures) not a picture") }
        if !r.problems.isEmpty { errorMessage = "Some couldn't be added:\n" + r.problems.prefix(5).joined(separator: "\n") }
        if r.added.isEmpty {
            if !parts.isEmpty && r.problems.isEmpty { show(Notice(id: "added-none", title: "No new pictures", detail: parts.joined(separator: " · ").capitalizedFirst, item: nil, undo: nil)) }
        } else {
            show(Notice(id: "added-\(r.added[0].id)", title: "Added \(r.added.count) picture\(r.added.count == 1 ? "" : "s")",
                        detail: (["They're in Candidates"] + parts).joined(separator: " · "), item: r.added[0].id, undo: nil))
            if kind == .library { showCandidates = true }
        }
        reload()
    }

    // MARK: status

    func requestLock(_ record: Record) {
        // A locked thing keeps the words and the day it was locked with.
        guard record.status != .locked else { return }
        selection = record.id; lockRequest = record
    }

    /// Chosen, candidate or locked. Taking a locked thing back asks first.
    func chooseStatus(_ record: Record, _ status: Status) {
        if status == .locked { requestLock(record); return }
        guard record.status != status else { return }
        if record.status == .locked { unlockRequest = UnlockRequest(record: record, to: status) } else { setStatus(record, status, why: nil) }
    }

    func confirmUnlock(_ request: UnlockRequest) {
        unlockRequest = nil
        setStatus(request.record, request.to, why: nil)
    }

    func setStatus(_ record: Record, _ status: Status, why: String?) {
        guard let ws = workspace, !(status == .locked && record.status == .locked) else { return }
        var written: Record?
        // Read it fresh: a session may have changed it since the wall was drawn.
        guard attempt({ let now = try ws.item(record.id); written = try ws.decide(record.id, rev: now.rev, to: status, why: why) }), let written else { reload(); return }
        rememberChange([(path: "items/\(written.id).json", rev: written.rev)], name: status == .locked ? "Lock" : status == .chosen ? "Mark as Chosen" : "Mark as Candidate", undo: canvasUndo)
        readAgain([record.id])
        // A candidate isn't on the wall; show candidates so it doesn't vanish from under you.
        if status == .candidate { showCandidates = true }
        selection = record.id
        reload()
    }

    func archive(_ record: Record) {
        guard let ws = workspace else { return }
        var written: Record?
        guard attempt({ let now = try ws.item(record.id); written = try ws.archive(record.id, rev: now.rev, by: .owner) }), let written else { reload(); return }
        rememberChange([(path: "items/\(written.id).json", rev: written.rev)], name: "Archive", undo: canvasUndo)
        readAgain([record.id])
        if selection == record.id { selection = nil }
        show(Notice(id: "archived-\(record.id)", title: "Put away “\(record.title)”", detail: "Nothing is deleted. ⌘Z brings it back", item: nil, undo: nil))
        reload()
    }

    /// `old` is put aside and the line records which one took over.
    func replace(_ old: Record, with new: Record) {
        replaceRequest = nil
        guard let ws = workspace else { return }
        var made: (item: Record, link: Record)?
        guard attempt({ let now = try ws.item(old.id); made = try ws.replace(old.id, rev: now.rev, with: new.id) }), let made else { reload(); return }
        rememberChange([(path: "items/\(made.item.id).json", rev: made.item.rev), (path: "links/\(made.link.id).json", rev: made.link.rev)], name: "Replace", undo: canvasUndo)
        readAgain([old.id])
        showCandidates = false
        selection = new.id
        reload()
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// Files dropped on the window.
struct PictureDrop: DropDelegate {
    let model: AppModel
    let undo: UndoManager?

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [.fileURL]) }
    func dropEntered(info: DropInfo) { model.dropCount = max(info.itemProviders(for: [.fileURL]).count, 1) }
    func dropExited(info: DropInfo) { model.dropCount = 0 }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .copy) }

    func performDrop(info: DropInfo) -> Bool {
        model.dropCount = 0
        let providers = info.itemProviders(for: [.fileURL])
        guard !providers.isEmpty else { return false }
        Task { @MainActor in
            var urls: [URL] = []
            for provider in providers {
                if let url = await Self.url(from: provider) { urls.append(url) }
            }
            model.addPictures(urls, undo: model.canvasUndo ?? undo)
        }
        return true
    }

    private static func url(from provider: NSItemProvider) async -> URL? {
        if let url = await loadFileURLItem(from: provider) { return url }
        return await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: URL.self) { url, _ in continuation.resume(returning: url) }
        }
    }

    private static func loadFileURLItem(from provider: NSItemProvider) async -> URL? {
        guard provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else { return nil }
        return await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let resolved: URL?
                if let url = item as? URL {
                    resolved = url
                } else if let data = item as? Data {
                    resolved = URL(dataRepresentation: data, relativeTo: nil)
                        ?? String(data: data, encoding: .utf8).flatMap { URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }
                } else if let text = item as? String {
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    resolved = URL(string: trimmed) ?? URL(fileURLWithPath: trimmed)
                } else {
                    resolved = nil
                }
                continuation.resume(returning: resolved)
            }
        }
    }
}
