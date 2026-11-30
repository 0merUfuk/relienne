#if DEBUG
import AppKit
import SwiftUI

/// Developer check only: `--click-script <file> --board <test board>` makes the app send mouse and key events
/// to its own window and print what changed after each one. It needs no access to the screen or the pointer.
/// One step per line: `click x y`, `double x y`, `key space|left|right|escape`, `wait seconds`, `shot name`, `drag x1 y1 x2 y2 [shot-name]`, `type words`, `undo`, `redo`, `dark`, `light`, and three that bypass the mouse:
/// `row n` (sidebar), `topic name` (the "Add a Whole Topic" menu), `candidates` (the View menu switch), `search words`.
/// Points are measured from the window's top left corner.
@MainActor
enum ClickCheck {
    static var script: URL? {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--click-script"), i + 1 < a.count, a.contains("--board") else { return nil }
        return URL(fileURLWithPath: a[i + 1])
    }

    static func run(_ model: AppModel) async {
        guard let script, let text = try? String(contentsOf: script, encoding: .utf8) else { return }
        for _ in 0..<80 where model.library.all.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
        try? await Task.sleep(for: .seconds(2))
        guard let window = NSApp.windows.first(where: { $0.contentView != nil && $0.frame.width > 600 }) else { print("no window"); NSApp.terminate(nil); return }
        window.setContentSize(NSSize(width: 1440, height: 885))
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
        func picture(_ name: String) {
            if let view = window.contentView?.superview, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: script.deletingLastPathComponent().appendingPathComponent("\(name).png"))
            }
        }
        var number = 0
        for line in text.split(separator: "\n") {
            let w = line.split(separator: " ").map(String.init)
            guard let op = w.first, !op.hasPrefix("#") else { continue }
            switch op {
            case "click", "double":
                if focused, let root = window.contentView?.superview { takeFirstClick(root) }
                let point = NSPoint(x: Double(w[1]) ?? 0, y: window.frame.height - (Double(w[2]) ?? 0))
                for count in 1...(op == "double" ? 2 : 1) {
                    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                        number += 1
                        if let e = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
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
            case "shot": picture(w[1]); continue
            case "row":
                // Selects a sidebar row through the list control itself (not a mouse click).
                func table(in view: NSView) -> NSTableView? { (view as? NSTableView) ?? view.subviews.lazy.compactMap { table(in: $0) }.first }
                guard let root = window.contentView?.superview, let list = table(in: root), let n = Int(w[1]), n < list.numberOfRows else { print("no sidebar row \(w[1])"); continue }
                list.selectRowIndexes([n], byExtendingSelection: false)
            case "drag":
                let from = NSPoint(x: Double(w[1]) ?? 0, y: window.frame.height - (Double(w[2]) ?? 0))
                let to = NSPoint(x: Double(w[3]) ?? 0, y: window.frame.height - (Double(w[4]) ?? 0))
                if focused, let root = window.contentView?.superview { takeFirstClick(root) }
                func send(_ type: NSEvent.EventType, _ p: NSPoint) async {
                    number += 1
                    if let e = NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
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
            case "undo": window.undoManager?.undo()
            case "redo": window.undoManager?.redo()
            case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
            case "light": NSApp.appearance = NSAppearance(named: .aqua)
            case "topic": model.addTopic(w.dropFirst().joined(separator: " "), undo: window.undoManager)
            case "candidates": model.showCandidates.toggle()
            case "search": model.search = w.dropFirst().joined(separator: " ")
            case "wait": try? await Task.sleep(for: .seconds(Double(w[1]) ?? 1)); continue
            default: print("unknown step \(line)"); continue
            }
            try? await Task.sleep(for: .milliseconds(700))
            print("\(line)  →  \(state(model))")
            if model.quickLook != nil { model.quickLook = nil; try? await Task.sleep(for: .milliseconds(300)) }
        }
        NSApp.terminate(nil)
    }

    private static func state(_ m: AppModel) -> String {
        let what = m.selected.map { "\($0.id) “\($0.title.prefix(40))”" } ?? "nothing"
        let quick = m.quickLook.map { "OPEN \($0.lastPathComponent) of \(m.quickLookItems.count)" } ?? "closed"
        if m.kind == .canvas {
            let places = m.cardsInOrder.map { "\($0.record.title.prefix(14))@\(Int($0.state.x)),\(Int($0.state.y))" }.joined(separator: "; ")
            return "Canvas \(m.boards.map(\.title)) open=\(m.board?.title ?? "-") renaming=\(m.renaming != nil)\(m.renaming == nil ? "" : " box=\"\((NSApp.windows.first { $0.frame.width > 600 }?.firstResponder as? NSTextView)?.string ?? "?")\"") zoom=\(Int((m.canvasView.zoom * 100).rounded()))% offset=\(Int(m.canvasView.offset.width)),\(Int(m.canvasView.offset.height)) tray=\(m.trayItems.count) quicklook \(quick) | selected \(what) | cards \(m.cardsInOrder.count): \(places)"
        }
        return "\(m.kind.rawValue) | \(m.mode.rawValue) | topic \(m.topic ?? "all") | round \(m.openRound ?? "-") | inspector \(m.showInspector ? "tab \(m.inspectorTab)" : "hidden") | quicklook \(quick) | selected \(what)"
    }
}
#endif
