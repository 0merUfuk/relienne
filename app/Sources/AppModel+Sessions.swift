import BoardCore
import BoardImport
import Foundation

/// The small message at the bottom when a session changes something.
struct Notice: Equatable, Identifiable {
    let id: String
    let title: String
    let detail: String
    /// The thing it's about, for Show.
    let item: String?
    /// Set when this one change can still be undone.
    let undo: String?
}

/// Your version of a note and the one a session saved while you were typing. `theirs` is nil if it was removed.
struct NoteConflict: Equatable, Identifiable {
    let id: String
    let mine: String
    let theirs: String?
    let who: String
    let at: CGPoint
}

/// What one activity entry did, in plain words.
struct ActivityWords {
    let library: Library
    let boards: [Record]

    private func title(_ id: String?) -> String { id.flatMap { library.all[$0]?.title } ?? "something" }

    func sentence(_ e: ActivityEntry) -> String {
        let who = e.role == "owner" ? "You" : e.actor
        let name = e.after["title"]?.stringValue ?? ""
        let parts = e.path.split(separator: "/").map(String.init)
        // Cards and frames live inside a canvas: boards/<canvas>/place/<item>.json
        if parts.count == 4, parts[0] == "boards" {
            let canvas = boards.first { $0.id == parts[1] }?.title ?? "a canvas"
            if parts[2] == "place" {
                let thing = title(String(parts[3].dropLast(5)))
                let did = e.action == "move" ? "moved \(thing) on" : e.action == "remove from canvas" ? "took \(thing) off" : "put \(thing) on"
                return "\(who) \(e.action == "undo" ? "undid a change to \(thing) on" : did) \(canvas)"
            }
            return "\(who) changed a frame on \(canvas)"
        }
        if parts.first == "purposes" {
            let did: String = switch e.action {
            case "add approach": "added the approach"
            case "put in approach": "put pictures in"
            case "take out of approach": "took pictures out of"
            case "confirm approach": "confirmed the approach"
            case "archive approach": "put away the approach"
            case "undo": "undid a change to"
            default: "changed the approach"
            }
            return "\(who) \(did) \(name)"
        }
        if parts.first == "links" {
            let did = e.after["archived"]?.boolValue == true ? "removed the line from" : e.fromRev == 0 ? "connected" : "changed the line from"
            return "\(who) \(did) \(title(e.after["from"]?.stringValue)) → \(title(e.after["to"]?.stringValue))"
        }
        let type = e.after["type"]?.stringValue
        let did: String = switch e.action {
        case "add decision": "added the decision"
        case "add art": "added the picture"
        case "add iteration": "added the round"
        case "add note": "added the note"
        case "add need": "asked for you:"
        case "edit note": "changed the note"
        case "restore note": "brought back the note"
        case "archive": type == "note" ? "removed the note" : type == "need" ? "marked as done:" : "put away"
        case "resolve need": "resolved"
        case "new canvas": "made the canvas"
        case "rename canvas": "renamed a canvas to"
        case "remove canvas": "removed the canvas"
        case "mark locked": "locked"
        case "mark chosen": "marked as chosen"
        case "mark candidate": "set back to candidate"
        case "mark superseded": "marked as replaced"
        case "edit": "edited"
        case "undo": "undid a change to"
        case "found another copy": "found another copy of"
        case "added to round": "added pictures to the round"
        default: e.action
        }
        return "\(who) \(did) \(name)"
    }
}

extension AppModel {
    var words: ActivityWords { ActivityWords(library: library, boards: boards) }
    var needs: [Record] { library.needs() }
    var staleNeeds: [Record] { library.staleNeeds() }

    /// Works out what sessions did since the last look and shows one message about it.
    func noticeSessionChanges() {
        let entries = activity                       // newest first
        guard let known = seenEntries else { seenEntries = Set(entries.map(\.entry)); return }
        let new = entries.filter { $0.role == "session" && !known.contains($0.entry) }
        seenEntries = known.union(entries.map(\.entry))
        guard !new.isEmpty else { return }
        for e in new where e.path.hasPrefix("items/") && e.after["archived"]?.boolValue != true {
            if e.action.hasPrefix("add ") || e.action.hasPrefix("mark ") { fresh.insert(String(e.path.dropFirst(6).dropLast(5))) }
        }
        // A burst arrives over several reads; while its notice is still up, it keeps counting from the start.
        noticeBatch = notice == nil ? new : new + noticeBatch
        let batch = noticeBatch
        // A decision matters most, then a request for you, then whatever came last.
        let chosen = batch.first { $0.action == "mark locked" || $0.action == "mark chosen" } ?? batch.first { $0.action == "add need" } ?? batch[0]
        let item = chosen.path.hasPrefix("items/") ? String(chosen.path.dropFirst(6).dropLast(5)) : nil
        let others = batch.count - 1
        var detail = chosen.ownerSaid.map { _ in chosen.after["page"] != nil ? "Your words and the page are attached" : "Your words are attached" } ?? ""
        if others > 0 { detail += (detail.isEmpty ? "" : " · ") + "and \(others) more change\(others == 1 ? "" : "s")" }
        if detail.isEmpty { detail = "just now" }
        // Undo is offered only when it's clear what it takes back: the one change, or the decision named in the title.
        let clear = others == 0 || chosen.action == "mark locked" || chosen.action == "mark chosen"
        // Pictures from the game folders arrive in bunches: say how many, not one of them.
        let arrived = batch.filter { $0.actor == Sync.actor.name && $0.action == "add art" }
        if !arrived.isEmpty, batch.allSatisfy({ $0.actor == Sync.actor.name }), let first = arrived.last {
            let rounds = Set(arrived.compactMap { $0.after["iteration"]?.stringValue }).sorted()
            return show(Notice(id: first.entry, title: "New from your game folders: " + MediaMark.count(arrived.compactMap { library.all[String($0.path.dropFirst(6).dropLast(5))] }),
                               detail: rounds.joined(separator: ", "), item: String(first.path.dropFirst(6).dropLast(5)), undo: nil))
        }
        show(Notice(id: chosen.entry, title: words.sentence(chosen), detail: detail, item: item,
                    undo: clear && undoable.contains(chosen.entry) && chosen.action != "add need" ? chosen.entry : nil))
    }

    /// The message stays 14 seconds after the last thing it counted.
    func show(_ new: Notice) {
        notice = new
        noticeShown += 1
        let this = noticeShown
        Task { try? await Task.sleep(for: .seconds(14)); if noticeShown == this { notice = nil } }
    }

    /// Takes back one change a session made. Refused if the thing has changed again since.
    func undoSessionChange(_ entry: String) {
        guard let ws = workspace else { return }
        notice = nil
        if attempt({ try ws.undo(entry, by: .owner) }) { undoable.remove(entry) }
        reload()
    }

    func showNotice() {
        guard let notice else { return }
        self.notice = nil
        guard let id = notice.item, let record = library.all[id], !record.isArchived else { showInspector = true; inspectorTab = 1; return }
        if record.type == .need { kind = .library; sidebar = .needsYou; selection = id }
        else if record.type == .note { kind = .canvas; if let board = boards.first(where: { layouts[$0.id]?[id] != nil }) { openCanvas(board.id) }; select(id) }
        else { showInLibrary(id) }
        showInspector = true; inspectorTab = 0
    }

    /// Closes a Needs You item with an answer (and optional decision) or a "no longer needed" reason. ⌘Z brings it back.
    func resolve(_ need: Record, resolution: NeedResolution, decision: NeedDecisionSpec? = nil, undo: UndoManager?) {
        guard let ws = workspace else { return }
        var result: NeedResolutionResult?
        guard attempt({
            let current = try ws.item(need.id)
            result = try ws.resolveNeed(need.id, rev: current.rev, resolution: resolution, decision: decision, by: .owner)
        }), let result else { reload(); return }
        resolveRequest = nil
        var written: [(path: String, rev: Int)] = [(path: "items/\(result.need.id).json", rev: result.need.rev)]
        var reloadIDs = [need.id]
        if let created = result.decision {
            written.insert((path: "items/\(created.id).json", rev: created.rev), at: 0)
            reloadIDs.append(created.id)
        }
        rememberChange(written, name: result.decision != nil ? "Resolve & Record Decision" : "Resolve Question", undo: undo ?? canvasUndo)
        readAgain(reloadIDs)
        if let created = result.decision {
            show(Notice(id: "resolved-\(need.id)", title: "Recorded decision “\(created.title)”",
                        detail: "Answered “\(need.title)”", item: created.id, undo: nil))
            if selection == need.id { selection = created.id }
        } else if selection == need.id {
            deselect()
        }
        reload()
    }

    // MARK: what sessions may do

    var sessionPermissions: BoardCore.Settings? { _ = permissionsVersion; return try? workspace?.settings() }

    func setSessionsMayLock(_ allowed: Bool) {
        attempt { try workspace?.setSessionsMayLock(allowed, by: .owner) }
        permissionsVersion += 1
    }
    func setSessionsMayAsk(_ allowed: Bool) {
        attempt { try workspace?.setSessionsMayAsk(allowed, by: .owner) }
        permissionsVersion += 1
    }

    // MARK: two edits at once

    /// Which session last changed a thing.
    func lastSession(on item: String) -> String {
        let entries = (try? workspace?.activity()) ?? []
        return entries.last { $0.path == "items/\(item).json" && $0.role == "session" }?.actor ?? "someone else"
    }

    func settle(_ conflict: NoteConflict, _ choice: ConflictChoice, undo: UndoManager?) {
        noteConflict = nil
        guard let board = boardID else { return }
        let spot = CardState(x: conflict.at.x.rounded(), y: conflict.at.y.rounded(), width: CardState.defaultWidth)
        switch choice {
        case .theirs: break
        case .mine:
            var edits: [CanvasEdit] = [.note(conflict.id, from: conflict.theirs, to: conflict.mine)]
            if cards[conflict.id] == nil { edits.append(.card(conflict.id, from: nil, to: spot)) }
            change(edits, on: board, name: "Keep My Note", undo: undo)
        case .both:
            let id = Self.newID("note")
            let beside = CardState.freeSpot(near: conflict.at, width: spot.width, avoiding: cards.map { rect($0.key, $0.value) })
            change([.note(id, from: nil, to: conflict.mine),
                    .card(id, from: nil, to: CardState(x: beside.x.rounded(), y: beside.y.rounded(), width: spot.width))], on: board, name: "Keep Both Notes", undo: undo)
        }
    }
}

enum ConflictChoice { case mine, theirs, both }
