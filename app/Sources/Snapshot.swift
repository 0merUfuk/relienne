#if DEBUG
import AppKit
import BoardImport
import SwiftUI

/// Developer check only: `--snapshot <folder>` steps through Library states, saves the window's own drawing
/// of each, then quits. It works with the screen locked, but system glass and blur may not be drawn faithfully.
@MainActor
enum Snapshot {
    static var folder: URL? {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--snapshot"), i + 1 < a.count else { return nil }
        return URL(fileURLWithPath: a[i + 1])
    }

    private static func draw(_ name: String, into folder: URL) {
        guard let view = NSApp.windows.first(where: { $0.contentView != nil && $0.frame.width > 600 })?.contentView?.superview,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { print("no window to draw"); return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("\(name).png"))
    }

    static func run(_ model: AppModel) async {
        guard let folder else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // `--auto-import` runs the same calls as Continue and Import. It insists on `--board`, so it can't touch a real board.
        if CommandLine.arguments.contains("--auto-import"), CommandLine.arguments.contains("--board"), case .welcome = model.stage, let game = model.suggestedGame {
            model.scan(game)
            var plan: ImportPlan?
            for _ in 0..<600 { if case .review(let p) = model.stage { plan = p; break }; try? await Task.sleep(for: .milliseconds(100)) }
            guard let plan else { print("auto-import: no review screen: \(model.errorMessage ?? "")"); NSApp.terminate(nil); return }
            try? await Task.sleep(for: .seconds(2))
            draw("00-review", into: folder)
            model.apply(plan, ImportChoice(decisions: Dictionary(uniqueKeysWithValues: plan.decisions.filter(\.startsTicked).map { ($0.id, $0.status) })))
            var sawProgress = false
            for _ in 0..<1200 {
                if case .importing(let done, let total) = model.stage, done > 0, !sawProgress { sawProgress = true; print("auto-import: progress \(done) of \(total)") }
                if case .ready = model.stage { break }
                try? await Task.sleep(for: .milliseconds(50))
            }
            if case .ready = model.stage { print("auto-import: board opened") } else { print("auto-import: board did not open") }
            if let message = model.errorMessage { print("auto-import: message: \(message)") }
        }
        for _ in 0..<80 where model.library.all.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
        func shot(_ name: String, dark: Bool = false, system: Bool = false, _ arrange: () -> Void) async {
            NSApp.appearance = system ? nil : NSAppearance(named: dark ? .darkAqua : .aqua)
            model.sidebar = .everything; model.kind = .library; model.mode = .topic; model.openRound = nil
            model.showCandidates = false; model.inspectorTab = 0; model.search = ""; model.showInspector = true
            model.selection = model.library.decided().first { !model.library.pictures(of: $0).isEmpty }?.id
            arrange()
            try? await Task.sleep(for: .seconds(2.5))
            draw(name, into: folder)
        }
        await shot("0-system", system: true) {}
        await shot("1-topic-light") {}
        await shot("2-topic-dark", dark: true) {}
        await shot("3-textcard") { model.selection = model.library.decided().first { model.library.pictures(of: $0).isEmpty }?.id }
        await shot("4-date", dark: true) { model.mode = .date }
        await shot("5-round") { model.mode = .date; model.openRound = "iter-101"; model.selection = model.library.pictures(of: model.library.all["iter-101"]!).first?.id }
        await shot("6-candidates") { model.sidebar = .topic("Tools"); model.showCandidates = true }
        await shot("8-switch-to-date") { model.selection = model.library.decided().last { !model.library.pictures(of: $0).isEmpty }?.id; model.mode = .date }
        await shot("7-search-activity", dark: true) { model.search = "sunset"; model.inspectorTab = 1 }
        NSApp.terminate(nil)
    }
}
#endif
