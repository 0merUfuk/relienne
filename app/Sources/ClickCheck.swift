#if DEBUG
import AppKit
import BoardCore
import BoardImport
import SwiftUI

/// Developer check only: `--click-script <file> --board <test board>` makes the app send mouse and key events
/// to its own window and print what changed after each one. It needs no access to the screen or the pointer.
/// One step per line: `click x y`, `double x y`, `key space|left|right|escape`, `wait seconds`, `shot name`, `shot-conflict name`, `shot-settings name`, `drag x1 y1 x2 y2 [shot-name]`, `shift-click`, `shift-drag`, `group`, `connect`, `tidy`, `note`, `view zoom x y`, `state`, `add-pictures folder`, `select title`, `status chosen|candidate|locked [why]`, `unlock-yes`, `archive-selected`, `replace-with title`, `drop-count n`, `shot-lock name`, `settle mine|theirs|both`, `notice-undo`, `notice-show`, `needs`, `done`, `may-lock on|off`, `type words`, `undo`, `redo`, `dark`, `light`, and three that bypass the mouse:
/// `row n` (sidebar), `topic name` (the "Add a Whole Topic" menu), `candidates` (the View menu switch), `search words`.
/// Points are measured from the window's top left corner.
@MainActor
enum ClickCheck {
    private static var started = false

    static var script: URL? {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--click-script"), i + 1 < a.count, a.contains("--board") else { return nil }
        return URL(fileURLWithPath: a[i + 1])
    }

    static func run(_ model: AppModel) async {
        guard !started, let script, let text = try? String(contentsOf: script, encoding: .utf8) else { return }
        started = true
        for _ in 0..<80 where model.library.all.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
        try? await Task.sleep(for: .seconds(2))
        guard let window = NSApp.windows.first(where: { $0.contentView != nil && $0.frame.width > 600 }) else { print("no window"); NSApp.terminate(nil); return }
        window.setContentSize(NSSize(width: 1440, height: 885))
        model.canvasUndo = window.undoManager
        try? await Task.sleep(for: .seconds(1))
        print("window \(Int(window.frame.width))x\(Int(window.frame.height)) active=\(NSApp.isActive) key=\(window.isKeyWindow)")
        print("start  \(state(model))")
        // A background window ignores the first click. With --as-focused the views take it, as they do when the window is in front.
        let focused = CommandLine.arguments.contains("--as-focused")
        var patched = Set<ObjectIdentifier>()
        func takeFirstClick(_ view: NSView) {
            let kind: AnyClass = type(of: view)
            if patched.insert(ObjectIdentifier(kind)).inserted {
                let block: @convention(block) (AnyObject, NSEvent?) -> Bool = { _, _ in true }
                class_replaceMethod(kind, #selector(NSView.acceptsFirstMouse(for:)), imp_implementationWithBlock(block), "B@:@")
            }
            view.subviews.forEach(takeFirstClick)
        }
        if focused { print("standing in for a focused window") }
        func picture(_ name: String) { draw(window.contentView?.superview, name) }
        func draw(_ view: NSView?, _ name: String) {
            if let view, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                let app = view.window?.appearance ?? NSApp.effectiveAppearance
                view.window?.layoutIfNeeded()
                app.performAsCurrentDrawingAppearance {
                    view.cacheDisplay(in: view.bounds, to: rep)
                }
                try? rep.representation(using: .png, properties: [:])?.write(to: script.deletingLastPathComponent().appendingPathComponent("\(name).png"))
            }
        }
        var number = 0
        for line in text.split(separator: "\n") {
            let w = line.split(separator: " ").map(String.init)
            guard let op = w.first, !op.hasPrefix("#") else { continue }
            switch op {
            case "check-games":
                let name = line.dropFirst(op.count).trimmingCharacters(in: .whitespaces)
                let fixture = script.deletingLastPathComponent().appendingPathComponent(name, isDirectory: true)
                guard await checkGames(model, importing: fixture) else { exit(1) }
                picture("f4-after-switch")
                guard let host = model.host, let firstBoard = model.workspace?.url else { exit(1) }
                host.open(firstBoard)
                window.setContentSize(NSSize(width: 850, height: 540))
                try? await Task.sleep(for: .milliseconds(400))
                let size = window.contentView?.bounds.size ?? .zero
                guard size.width > 0, size.height > 0, size.width <= 900, size.height <= 600 else {
                    print("FAIL: compact window landed at \(size)")
                    exit(1)
                }
                for mode in ViewKind.allCases {
                    host.model.kind = mode
                    try? await Task.sleep(for: .milliseconds(450))
                    picture("f5-" + mode.rawValue.lowercased())
                }
                print("PASS: recorded all \(ViewKind.allCases.count) views at \(Int(size.width))x\(Int(size.height))")
                exit(0)
            case "click", "double", "shift-click":
                if focused, let root = window.contentView?.superview { takeFirstClick(root) }
                let point = NSPoint(x: Double(w[1]) ?? 0, y: window.frame.height - (Double(w[2]) ?? 0))
                for count in 1...(op == "double" ? 2 : 1) {
                    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                        number += 1
                        if let e = NSEvent.mouseEvent(with: type, location: point, modifierFlags: op == "shift-click" ? .shift : [], timestamp: ProcessInfo.processInfo.systemUptime,
                            windowNumber: window.windowNumber, context: nil, eventNumber: number, clickCount: count, pressure: type == .leftMouseDown ? 1 : 0) {
                            NSApp.postEvent(e, atStart: false)
                        }
                        try? await Task.sleep(for: .milliseconds(40))
                    }
                }
            case "key":
                let keys: [String: (UInt16, String)] = ["space": (49, " "), "delete": (51, "\u{7F}"), "return": (36, "\r"), "left": (123, "\u{F702}"), "right": (124, "\u{F703}"), "escape": (53, "\u{1B}")]
                guard let (code, characters) = keys[w[1]] else { print("unknown key \(w[1])"); continue }
                for type in [NSEvent.EventType.keyDown, .keyUp] {
                    if let e = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code) {
                        window.sendEvent(e)
                    }
                }
                // Keys go straight to the window (a background app has no key window), skipping the app's event loop.
                // One empty event lets the loop finish its turn, which is what closes an undo step.
                if let tick = NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, subtype: 0, data1: 0, data2: 0) { NSApp.postEvent(tick, atStart: false) }
            case "shot": picture(w[1]); continue
            case "shot-settings", "shot-conflict", "shot-resolve", "shot-decisions":
                // Sheets drawn on their own: a sheet can't be photographed in place.
                let scheme = AppHost.colorScheme(for: UserDefaults.standard.string(forKey: "appearance") ?? "system")
                let content: AnyView
                let size: NSSize
                if op == "shot-settings" {
                    content = AnyView(AgentSettings().environment(model).preferredColorScheme(scheme))
                    size = NSSize(width: 620, height: 450)
                } else if op == "shot-conflict", let conflict = model.noteConflict {
                    content = AnyView(NoteConflictSheet(conflict: conflict).environment(model).background(Theme.card).preferredColorScheme(scheme))
                    size = .zero
                } else if op == "shot-resolve", let need = model.needs.first ?? model.library.needs().first {
                    content = AnyView(ResolveNeedSheet(need: need).environment(model).background(Theme.card).preferredColorScheme(scheme))
                    size = NSSize(width: 480, height: 390)
                } else if op == "shot-decisions" {
                    let sample = ImportPlan(sources: [], iterations: [], decisions: [
                        DecisionPlan(id: "d1", title: "The climb into winter: approved", status: .chosen, date: "2026-12-25", quote: "Yes, like this", page: nil, iteration: "iter-168", topic: "Environment", picks: [], sourceFile: "direction-log.md", sourceLine: 849, text: "The climb into winter: approved (owner, 2026-12-25: \"Yes, like this\").", doubt: nil),
                        DecisionPlan(id: "d2", title: "The climb into winter, the lead's proposal from the owner's ideas", status: .chosen, date: "2026-12-25", quote: nil, page: nil, iteration: "iter-168", topic: "Environment", picks: [], sourceFile: "direction-log.md", sourceLine: 848, text: "The climb into winter, the lead's proposal (2026-12-25).", doubt: "it isn't written as \"(owner, date)\""),
                        DecisionPlan(id: "d3", title: "New cars: approved", status: .chosen, date: "2026-12-28", quote: "Looks great", page: nil, iteration: nil, topic: "Environment", picks: [], sourceFile: "direction-log.md", sourceLine: 854, text: "New cars: approved (owner, 2026-12-28).", doubt: nil),
                        DecisionPlan(id: "d4", title: "Snow and ice look: approved", status: .locked, date: "2026-12-28", quote: "Yes", page: nil, iteration: "iter-167", topic: "Environment", picks: [], sourceFile: "direction-log.md", sourceLine: 853, text: "Snow and ice look: approved (owner, 2026-12-28).", doubt: nil),
                    ], placeholders: 0)
                    content = AnyView(DecisionReviewSheet(plan: sample).environment(model).background(Theme.wall).preferredColorScheme(scheme))
                    size = NSSize(width: 820, height: 560)
                } else { print("nothing to draw for \(op)"); continue }
                let host = NSHostingView(rootView: content)
                host.frame = NSRect(origin: .zero, size: size == .zero ? host.fittingSize : size)
                let holder = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
                holder.contentView = host
                holder.appearance = scheme.map { NSAppearance(named: $0 == .dark ? .darkAqua : .aqua)! } ?? NSApp.appearance
                try? await Task.sleep(for: .milliseconds(500))
                draw(host, w[1])
                continue
            case "row":
                // Selects a sidebar row through the list control itself (not a mouse click).
                func table(in view: NSView) -> NSTableView? { (view as? NSTableView) ?? view.subviews.lazy.compactMap { table(in: $0) }.first }
                guard let root = window.contentView?.superview, let list = table(in: root), let n = Int(w[1]), n < list.numberOfRows else { print("no sidebar row \(w[1])"); continue }
                list.selectRowIndexes([n], byExtendingSelection: false)
            case "drag", "shift-drag":
                let from = NSPoint(x: Double(w[1]) ?? 0, y: window.frame.height - (Double(w[2]) ?? 0))
                let to = NSPoint(x: Double(w[3]) ?? 0, y: window.frame.height - (Double(w[4]) ?? 0))
                if focused, let root = window.contentView?.superview { takeFirstClick(root) }
                func send(_ type: NSEvent.EventType, _ p: NSPoint) async {
                    number += 1
                    if let e = NSEvent.mouseEvent(with: type, location: p, modifierFlags: op == "shift-drag" ? .shift : [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, eventNumber: number, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1) {
                        NSApp.postEvent(e, atStart: false)
                    }
                    try? await Task.sleep(for: .milliseconds(30))
                }
                await send(.leftMouseDown, from)
                for step in 1...12 {
                    let t = Double(step) / 12
                    await send(.leftMouseDragged, NSPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t))
                }
                // `drag … hold` takes a picture before letting go
                if w.count > 5 { try? await Task.sleep(for: .milliseconds(600)); picture(w[5]) }
                await send(.leftMouseUp, to)
            case "type":
                if let field = window.firstResponder as? NSTextView { field.insertText(w.dropFirst().joined(separator: " "), replacementRange: field.selectedRange()) }
                else { print("nothing is being typed into") }
            case "view": model.setCanvasView(CanvasView(zoom: Double(w[1]) ?? 1, offset: CGSize(width: Double(w[2]) ?? 0, height: Double(w[3]) ?? 0)))
            case "state": break
            case "add-pictures":
                let folder = URL(fileURLWithPath: w[1])
                let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).sorted { $0.path < $1.path }
                model.addPictures(files, undo: window.undoManager)
                try? await Task.sleep(for: .seconds(3))
            case "deselect": model.deselect()
            case "select":
                let wanted = w.dropFirst().joined(separator: " ")
                if let r = model.library.all.values.sorted(by: { $0.id < $1.id }).first(where: { $0.title.hasPrefix(wanted) && !$0.isArchived }) { model.selection = r.id } else { print("nothing called \(wanted)") }
            case "status":
                guard let record = model.selected else { print("nothing selected"); continue }
                let status = Status(rawValue: w[1]) ?? .chosen
                if status == .locked { model.requestLock(record); if w.count > 2 { model.lockRequest = nil; model.setStatus(record, .locked, why: w.dropFirst(2).joined(separator: " ")) } }
                else { model.chooseStatus(record, status) }
            case "unlock-yes": if let r = model.unlockRequest { model.confirmUnlock(r) } else { print("no unlock question") }
            case "archive-selected": if let r = model.selected { model.archive(r) }
            case "replace-with":
                if let old = model.selected, let new = model.library.all.values.first(where: { $0.id != old.id && $0.title.hasPrefix(w.dropFirst().joined(separator: " ")) }) { model.replace(old, with: new) } else { print("nothing to replace with") }
            case "drop-count": model.dropCount = Int(w[1]) ?? 0
            case "shot-lock":
                guard let record = model.selected else { print("nothing selected"); continue }
                let scheme = AppHost.colorScheme(for: UserDefaults.standard.string(forKey: "appearance") ?? "system")
                let host = NSHostingView(rootView: LockSheet(record: record).environment(model).background(Theme.card).preferredColorScheme(scheme))
                host.frame = NSRect(origin: .zero, size: host.fittingSize)
                let holder = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
                holder.contentView = host; holder.appearance = NSApp.appearance
                try? await Task.sleep(for: .seconds(1)); draw(host, w[1]); continue
            case "shot-replace":
                guard let record = model.selected else { print("nothing selected"); continue }
                let scheme = AppHost.colorScheme(for: UserDefaults.standard.string(forKey: "appearance") ?? "system")
                let host = NSHostingView(rootView: ReplaceSheet(record: record).environment(model).background(Theme.card).preferredColorScheme(scheme))
                host.frame = NSRect(origin: .zero, size: host.fittingSize)
                let holder = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
                holder.contentView = host; holder.appearance = NSApp.appearance
                try? await Task.sleep(for: .seconds(1)); draw(host, w[1]); continue
            case "shot-settings-tabs":
                let host = NSHostingView(rootView: SettingsTabs().environment(model))
                host.frame = NSRect(origin: .zero, size: NSSize(width: 620, height: 490))
                let holder = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
                holder.contentView = host; holder.appearance = NSApp.appearance
                try? await Task.sleep(for: .seconds(1)); draw(host, w[1]); continue
            // Taking turns with a script that changes the board from outside: `signal x` writes x.ready,
            // `await x` waits for x.done and gives the app a moment to notice the change.
            case "signal": try? Data().write(to: script.deletingLastPathComponent().appendingPathComponent("\(w[1]).ready")); continue
            case "await":
                let marker = script.deletingLastPathComponent().appendingPathComponent("\(w[1]).done")
                for _ in 0..<1200 where !FileManager.default.fileExists(atPath: marker.path) { try? await Task.sleep(for: .milliseconds(100)) }
                try? await Task.sleep(for: .seconds(2))
            case "settle": if let c = model.noteConflict { model.settle(c, w[1] == "mine" ? .mine : w[1] == "both" ? .both : .theirs, undo: window.undoManager) } else { print("no conflict to settle") }
            case "notice-undo": if let entry = model.notice?.undo { model.undoSessionChange(entry) } else { print("nothing to undo in the notice") }
            case "notice-show": model.showNotice()
            case "needs": model.kind = .library; model.sidebar = .needsYou
            case "library": model.kind = .library; model.sidebar = .everything; model.openRound = nil; model.lookAlikeOf = nil
            case "mode": model.mode = w.count > 1 && w[1] == "date" ? .date : .topic
            case "inspector":
                if w.count > 1 {
                    if w[1] == "on" { model.showInspector = true }
                    else if w[1] == "off" { model.showInspector = false }
                    else if w[1] == "0" || w[1] == "1" { model.showInspector = true; model.inspectorTab = Int(w[1]) ?? 0 }
                }
            case "studio-chrome":
                if w.count > 1 { model.studioChrome = w[1] == "on" } else { model.studioChrome.toggle() }
            case "canvas": model.kind = .canvas; model.canvasMode = .layouts
            case "graph":
                model.kind = .canvas; model.canvasMode = .graph
                for _ in 0..<200 where model.graphPositions.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
                model.fitGraph()
            case "node":
                // Picks a dot by the start of its title (a picture, round or decision) the way a click would.
                let wanted = w.dropFirst().joined(separator: " ")
                if let id = model.graph.nodes.first(where: { $0.title.hasPrefix(wanted) || $0.id == wanted })?.id { model.clickGraph(id) } else { print("no dot \(wanted)") }
            case "hover-node":
                let wanted = w.dropFirst().joined(separator: " ")
                model.graphHover = model.graph.nodes.first(where: { $0.title.hasPrefix(wanted) || $0.id == wanted })?.id
            case "unhover": model.graphHover = nil
            case "size": window.setContentSize(NSSize(width: Double(w[1]) ?? 1440, height: Double(w[2]) ?? 885))
            case "canvas-size": print("canvasSize", model.canvasSize, "around frame", model.aroundFrame, "view", model.canvasView, "override", model.aroundOverride != nil)
            case "bench":
                func ms(_ f: () -> Void) -> Double { let t = ContinuousClock.now; f(); let d = ContinuousClock.now - t; return Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15 }
                let g = model.graph
                print("bench nodes \(g.nodes.count) edges \(g.edges.count)")
                print("bench build graph ms", ms { _ = BoardGraph(items: Array(model.library.all.values), links: model.workspace?.links() ?? []) })
                print("bench overview layout ms", ms { _ = GraphLayout.compute(g, previous: [:]) })
                var worst = 0.0, worstID = ""
                for n in g.nodes where n.kind != .picture { let t = ms { _ = AroundLayout.compute(g, centre: n.id, width: 1500, height: 800) }; if t > worst { worst = t; worstID = n.id } }
                print("bench around worst ms", worst, worstID)
                print("bench outline all ms", ms { _ = OutlineLayout.compute(g, topic: nil) })
                print("bench outline topic ms", ms { _ = OutlineLayout.compute(g, topic: "Platform") })
                print("bench constellation cold ms", ms { model.constellationCache = nil; _ = model.constellation })
                print("bench constellation cached ms", ms { _ = model.constellation })
                print("bench needIDs cold ms", ms { model.graphNeedIDsCache = nil; _ = model.graphNeedIDs })
                print("bench needIDs cached ms", ms { _ = model.graphNeedIDs })
            case "join":
                // join <from title or id> | <to title or id>: what finishing a drag from one dot onto another does
                let ends = w.dropFirst().joined(separator: " ").split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                func find(_ s: String) -> String? { model.graph.nodes.first(where: { $0.title.hasPrefix(s) || $0.id == s })?.id }
                if ends.count == 2, let a = find(ends[0]), let b = find(ends[1]) { model.beginGraphLink(a, b) } else { print("join: need two dots") }
            case "around-edges": print("around drawn edges:", model.aroundLayout?.edges.filter { $0.kind == .drawn || $0.kind == .replaces }.map { "\($0.from)>\($0.to) \($0.label)" } ?? [], "graph drawn:", model.graph.edges.filter { $0.kind == .drawn }.count)
            case "join-label": model.saveGraphLink(label: w.dropFirst().joined(separator: " ") == "-" ? "" : w.dropFirst().joined(separator: " "), undo: window.undoManager)
            case "look": model.graphLook = GraphLook.allCases.first { $0.rawValue.lowercased().hasPrefix(w[1].lowercased()) } ?? .auto
            case "pick-topic":
                let wanted = w.dropFirst().joined(separator: " ")
                model.sidebar = wanted == "none" ? .everything : .topic(wanted)
            case "mark":
                // several cards on the open canvas at once, by the start of their titles, separated by |
                let wanted = w.dropFirst().joined(separator: " ").split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                let ids = model.library.all.values.filter { r in model.cards[r.id] != nil && wanted.contains { r.title.hasPrefix($0) } }.map(\.id)
                model.marked = ids.sorted(); model.selection = ids.sorted().first
            case "done": if let need = model.needs.first { model.resolve(need, resolution: .answered("Checked during UI verification"), undo: window.undoManager) } else { print("nothing to mark done") }
            case "may-lock": model.setSessionsMayLock(w[1] == "on")
            case "group": model.groupInFrame(undo: window.undoManager)
            case "connect": model.connectSelected()
            case "tidy": model.tidySelected(undo: window.undoManager)
            case "note": model.newNote()
            case "undo": window.undoManager?.undo()
            case "redo": window.undoManager?.redo()
            case "dark": AppHost.setAppearance("dark")
            case "light": AppHost.setAppearance("light")
            case "topic": model.addTopic(w.dropFirst().joined(separator: " "), undo: window.undoManager)
            case "populate": model.populateVisualWall(undo: window.undoManager)
            case "pureref": model.populatePureRefMosaic(undo: window.undoManager)
            case "new-canvas": model.newCanvas()
            case "zoom-frame":
                let target = w.dropFirst().joined(separator: " ")
                if let fid = model.frames.first(where: { $0.value.title.hasPrefix(target) })?.key { model.zoomToFrame(fid) }
            case "focus": model.toggleCanvasFocus()
            case "candidates": model.showCandidates.toggle()
            case "search": model.search = w.dropFirst().joined(separator: " ")
            case "purpose": model.kind = .purpose
            case "job": model.pickJob(w.dropFirst().joined(separator: " "))
            case "part": model.pickPart(w.dropFirst().joined(separator: " "))
            case "approach": if let a = model.purposes.approaches.first(where: { $0.title == w.dropFirst().joined(separator: " ") }) { model.pickApproach(a) } else { print("no approach") }
            case "unsorted": model.purposeShowsUnsorted = true
            case "confirm": if let a = model.purposePath.approach { model.confirm(a) }
            case "move-to":
                if let art = model.selected, let to = model.purposes.approaches.first(where: { $0.title == w.dropFirst().joined(separator: " ") }) { model.putPicture(art, in: to.id, from: model.purposePath.approach?.id) } else { print("nothing to move") }
            case "looks": if let r = model.selected, let art = model.library.pictures(of: r).first { model.showLookAlikes(of: art) } else { print("nothing selected") }
            case "same-round": if let r = model.selected, let art = model.library.pictures(of: r).first { model.showRound(of: art) } else { print("nothing selected") }
            case "copy-chat":
                model.copyForChat()
                print("clipboard=\(NSPasteboard.general.string(forType: .string)?.replacingOccurrences(of: "\n", with: " | ") ?? "")")
            case "type-search":
                func findSearch(_ view: NSView) -> NSSearchField? {
                    (view as? NSSearchField) ?? view.subviews.lazy.compactMap { findSearch($0) }.first
                }
                guard let root = window.contentView?.superview, let sf = findSearch(root) else {
                    print("FAIL: no NSSearchField found")
                    exit(1)
                }
                window.makeKeyAndOrderFront(nil)
                window.makeFirstResponder(sf)
                try? await Task.sleep(for: .milliseconds(150))
                let word = w.dropFirst().joined(separator: " ")
                let half = word.index(word.startIndex, offsetBy: max(1, word.count / 2))
                for (partIndex, chunk) in [String(word[..<half]), String(word[half...])].enumerated() {
                    for ch in chunk {
                        if let editor = window.firstResponder as? NSTextView {
                            editor.insertText(String(ch), replacementRange: editor.selectedRange())
                        } else {
                            print("FAIL: lost search field focus before '\(ch)', firstResponder=\(String(describing: window.firstResponder))")
                            exit(1)
                        }
                        try? await Task.sleep(for: .milliseconds(40))
                    }
                    if partIndex == 0 { try? await Task.sleep(for: .milliseconds(500)) }
                }
                try? await Task.sleep(for: .milliseconds(250))
                guard let editor = window.firstResponder as? NSTextView,
                      editor.string == word,
                      editor.selectedRange().length == 0,
                      model.kind == .library else {
                    let cur = (window.firstResponder as? NSTextView)?.string ?? "not-editing"
                    let sel = (window.firstResponder as? NSTextView)?.selectedRange() ?? NSRange()
                    print("FAIL: search typing state cur=\(cur) sel=\(sel) kind=\(model.kind.rawValue)")
                    exit(1)
                }
                print("PASS: typed \"\(word)\" from Purpose without losing focus or selecting text")
            case "wait": try? await Task.sleep(for: .seconds(Double(w[1]) ?? 1)); continue
            default: print("unknown step \(line)"); continue
            }
            // Let the app's event loop finish this step, which is what closes an Undo step.
            if let tick = NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, subtype: 0, data1: 0, data2: 0) { NSApp.postEvent(tick, atStart: false) }
            try? await Task.sleep(for: .milliseconds(700))
            let history = window.undoManager.map { "undo=\"\($0.undoActionName)\" open-groups=\($0.groupingLevel)" } ?? ""
            print("\(line)  →  \(history) \(state(model))")
            if model.quickLook != nil { model.quickLook = nil; try? await Task.sleep(for: .milliseconds(300)) }
        }
        fflush(stdout)
        exit(0)         // an open sheet would stop a polite quit
    }

    private static func checkGames(_ original: AppModel, importing fixture: URL) async -> Bool {
        guard let host = original.host, let originalBoard = original.workspace?.url, original.options.board != nil,
              fixture.deletingLastPathComponent().standardizedFileURL.path == originalBoard.deletingLastPathComponent().standardizedFileURL.path else {
            print("FAIL: fixture and explicit test board must be in the same folder")
            return false
        }
        func waitFor(_ ready: @MainActor () -> Bool) async -> Bool {
            for _ in 0..<100 {
                if ready() { return true }
                try? await Task.sleep(for: .milliseconds(100))
            }
            return false
        }
        original.kind = .purpose
        original.showInspector = false
        host.addGame()
        guard host.model.cameFrom == originalBoard else { print("FAIL: add game lost return board"); return false }
        host.model.scan(fixture)
        guard await waitFor({ if case .review = host.model.stage { true } else { false } }),
              case .review(let plan) = host.model.stage else {
            print("FAIL: fixture did not reach import review: \(host.model.errorMessage ?? "")")
            return false
        }
        host.model.apply(plan, ImportChoice(decisions: [:], includeIterationsBelow: true))
        let fixtureName = AppModel.gameName(fixture)
        guard await waitFor({ host.model.game == fixtureName && !host.model.library.all.isEmpty }),
              let imported = host.model.workspace?.url, imported.standardizedFileURL.path != originalBoard.standardizedFileURL.path,
              host.model.errorMessage == nil,
              let entry = host.model.games.first(where: { $0.url.standardizedFileURL.path == imported.standardizedFileURL.path }) else {
            print("FAIL: fixture board did not import independently. Open game: \(host.model.game), items: \(host.model.library.all.count), games: \(host.model.games.map(\.name)), error: \(host.model.errorMessage ?? "none")")
            return false
        }
        print("PASS: fixture imported to its own board")
        host.model.setWatching(entry, false)
        host.model.setSessionBranches(false)
        host.model.changeGameSettings { $0.sessionNotes = fixture.appendingPathComponent("session-notes.md").path }
        host.open(originalBoard)
        guard await waitFor({ host.model.game == original.game && !host.model.library.all.isEmpty }),
              host.model.workspace?.url.standardizedFileURL.path == originalBoard.standardizedFileURL.path,
              host.model.kind == .purpose, !host.model.showInspector else {
            print("FAIL: could not return to first game")
            return false
        }
        print("PASS: returned to first game and restored its view")
        host.open(imported)
        guard await waitFor({ host.model.game == fixtureName && !host.model.library.all.isEmpty }),
              let settings = host.model.sessionPermissions, !settings.watching, !settings.sessionBranches,
              settings.sessionNotes == fixture.appendingPathComponent("session-notes.md").path else {
            print("FAIL: fixture settings did not survive reopening")
            return false
        }
        host.model.showInspector = true
        host.model.inspectorTab = 1
        try? await Task.sleep(for: .milliseconds(400))
        print("PASS: reopened fixture and recovered its settings")
        let duplicate = fixture.deletingLastPathComponent().appendingPathComponent("different-source/" + fixture.lastPathComponent)
        if FileManager.default.fileExists(atPath: duplicate.path) {
            host.addGame()
            host.model.scan(duplicate)
            guard await waitFor({ if case .review = host.model.stage { true } else { false } }),
                  case .review(let plan) = host.model.stage else {
                print("FAIL: second source did not reach review")
                return false
            }
            host.model.apply(plan, ImportChoice(decisions: [:], includeIterationsBelow: true))
            guard await waitFor({ host.model.errorMessage != nil }),
                  host.model.errorMessage?.contains("already belongs to a different game folder") == true else {
                print("FAIL: different game with the same name was not refused")
                return false
            }
            host.model.errorMessage = nil
            host.open(imported)
            guard await waitFor({ host.model.game == fixtureName && host.model.library.all.count == 2 }) else {
                print("FAIL: refusing a second source changed the fixture board")
                return false
            }
            print("PASS: refused a different source with the same game name")
        }
        return true
    }

    private static func state(_ m: AppModel) -> String {
        var sessions: [String] = []
        if !m.needs.isEmpty { sessions.append("needs=\(m.needs.map(\.title).joined(separator: " + "))") }
        if let n = m.notice { sessions.append("notice=\"\(n.title) — \(n.detail)\"\(n.undo != nil ? " [Undo]" : "")") }
        if let c = m.noteConflict { sessions.append("CONFLICT mine=\"\(c.mine)\" theirs=\"\(c.theirs ?? "(removed)")\" by \(c.who)") }
        if !m.fresh.isEmpty { sessions.append("new=\(m.fresh.count)") }
        if !m.undoable.isEmpty { sessions.append("undoable=\(m.undoable.count)") }
        if let r = m.selected, r.type == .art || r.type == .decision { sessions.append("\(r.title.prefix(18)): \(r.status?.rawValue ?? "no status")\(r.isArchived ? " ARCHIVED" : "")\(r["quote"]?.stringValue.map { " “\($0)”" } ?? "")\(r["decidedOn"]?.stringValue.map { " on \($0)" } ?? "")") }
        if m.showCandidates { sessions.append("candidates shown") }
        return sessions.map { "{\($0)} " }.joined() + screen(m)
    }

    private static func screen(_ m: AppModel) -> String {
        let what = m.selected.map { "\($0.id) “\($0.title.prefix(40))”" } ?? "nothing"
        let quick = m.quickLook.map { "OPEN \($0.lastPathComponent) of \(m.quickLookItems.count)" } ?? "closed"
        if m.kind == .canvas {
            let name = { (id: String) in String((m.library.all[id]?.title ?? id).prefix(12)) }
            let places = m.cardsInOrder.map { "\(name($0.record.id))@\(Int($0.state.x)),\(Int($0.state.y))" }.joined(separator: "; ")
            let frames = m.frames.values.map { "\($0.title)[\(Int($0.x)),\(Int($0.y)) \(Int($0.width))x\(Int($0.height))]" }.sorted().joined(separator: " ")
            let lines = m.linksHere.map { "\(name($0.link.from))→\(name($0.link.to))“\($0.link.label)”" }.joined(separator: " ")
            var extra: [String] = []
            if m.marked.count > 1 { extra.append("group=\(m.marked.map(name).joined(separator: "+"))") }
            if let id = m.selectedFrame { extra.append("frame-selected=\(m.frames[id]?.title ?? "?")") }
            if m.selectedLink != nil { extra.append("line-selected") }
            if let d = m.noteDraft { extra.append("writing-note=\"\(d.text)\"") }
            if let b = m.linkBox { extra.append("label-box=\"\(b.label)\"") }
            if m.renaming != nil || m.renamingFrame != nil {
                extra.append("name-box=\"\((NSApp.windows.first { $0.frame.width > 600 }?.firstResponder as? NSTextView)?.string ?? "?")\"")
            }
            return "Canvas \(m.board?.title ?? "-") zoom=\(Int((m.canvasView.zoom * 100).rounded()))% offset=\(Int(m.canvasView.offset.width)),\(Int(m.canvasView.offset.height)) tray=\(m.trayItems.count) quicklook \(quick) selected=\(m.selection.map(name) ?? "-") \(extra.joined(separator: " ")) | cards \(m.cardsInOrder.count): \(places) | frames: \(frames) | lines: \(lines)"
        }
        if m.kind == .purpose && !m.searching {
            let p = m.purposePath
            let shown = m.purposeShowsUnsorted ? m.purposes.unsorted(topic: m.topic).count : p.approach.map { m.purposes.pictures(of: $0).count } ?? 0
            return "Purpose | \(m.purposeShowsUnsorted ? "NOT SORTED" : "\(p.job ?? "-") > \(p.part ?? "-") > \(p.approach?.title ?? "-")\(p.approach?.status == .chosen ? " [confirmed]" : "")") | \(shown) pictures | selected \(what)"
        }
        if m.searching {
            let f = m.library.results(topic: m.topic, search: m.search)
            return "\(m.kind.rawValue) | Search “\(m.search)” | decided \(f.decided.count) pictures \(f.pictures.count) from-rounds \(f.fromRounds.count) textures \(f.textures.count) | round \(m.openRound ?? "-") | selected \(what)"
        }
        if let id = m.lookAlikeOf, let art = m.library.all[id] { return "Looks like “\(art.title)” | \(m.library.lookAlikes(of: art, looks: m.looks).count) found | selected \(what)" }
        return "\(m.kind.rawValue) | \(m.mode.rawValue) | topic \(m.topic ?? "all") | round \(m.openRound ?? "-") | inspector \(m.showInspector ? "tab \(m.inspectorTab)" : "hidden") | quicklook \(quick) | selected \(what)"
    }
}
#endif
