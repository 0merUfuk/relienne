import AppKit
import BoardCore
import BoardImport
import SwiftUI
import UserNotifications

/// Holds the game on screen. Switching games makes a fresh one, so nothing of the last game lingers.
@MainActor @Observable
final class AppHost {
    private(set) var model: AppModel

    init() {
        model = AppModel()
        model.host = self
        Self.applyAppearance()
        Self.clearOld3DViews()
    }

    func open(_ board: URL) {
        guard board.standardizedFileURL.path != model.workspace?.url.standardizedFileURL.path else { return }
        replace(AppModel(board: board))
    }

    /// The first-run screens again, with a way back to the game you were in.
    func addGame() {
        replace(AppModel(adding: model.workspace?.url ?? model.cameFrom))
    }

    private func replace(_ new: AppModel) {
        model.close()
        model = new
        new.host = self
    }

    static func colorScheme(for choice: String) -> ColorScheme? {
        choice == "dark" ? .dark : choice == "light" ? .light : nil
    }

    static func applyAppearance() {
        let choice = UserDefaults.standard.string(forKey: "appearance")
        let resolved: NSAppearance? = choice == "light" ? NSAppearance(named: .aqua) : choice == "dark" ? NSAppearance(named: .darkAqua) : nil
        NSApplication.shared.appearance = resolved
        func syncTree(_ view: NSView, isRoot: Bool) {
            if !isRoot, let app = view.appearance {
                let wantDark = resolved?.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                let hasDark = app.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                if resolved == nil || wantDark != hasDark {
                    view.appearance = resolved
                }
            }
            view.needsDisplay = true
            for sub in view.subviews { syncTree(sub, isRoot: false) }
        }
        for window in NSApplication.shared.windows {
            window.appearance = resolved
            if let root = window.contentView?.superview ?? window.contentView {
                syncTree(root, isRoot: true)
                root.layoutSubtreeIfNeeded()
            }
            window.displayIfNeeded()
        }
    }

    static func setAppearance(_ choice: String) {
        UserDefaults.standard.set(choice, forKey: "appearance")
        applyAppearance()
    }

    static func toggleLightDark() {
        let current = UserDefaults.standard.string(forKey: "appearance")
        let isDarkNow: Bool = current == "dark" || (current != "light" && NSApplication.shared.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
        setAppearance(isDarkNow ? "light" : "dark")
    }

    /// The 3D views are large and quick to remake, so a week is long enough to keep one.
    private static func clearOld3DViews() {
        let folder = AppModel.threeDFolder
        let week = Date(timeIntervalSinceNow: -7 * 24 * 3600)
        for entry in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
            if let changed = try? entry.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, changed < week {
                try? FileManager.default.removeItem(at: entry)
            }
        }
    }
}

struct GameEntry: Identifiable, Equatable {
    var id: String { url.path }
    let name: String
    let url: URL
    let folder: String?
    var watching: Bool
}

extension AppModel {
    static var threeDFolder: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("\(Bundle.main.bundleIdentifier ?? "relienne")/3d")
    }

    /// Where boards are kept. A copy opened on a test board looks only beside that board.
    var boardsFolder: URL {
        if let board = options.board { return board.deletingLastPathComponent() }
        if let chosen = UserDefaults.standard.string(forKey: "boardsFolder") { return URL(fileURLWithPath: chosen) }
        return Product.defaultBoardsFolder()
    }

    /// Every board in that folder, and the one on screen wherever it is.
    func findGames() {
        var urls = ((try? FileManager.default.contentsOfDirectory(at: boardsFolder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == Product.packageExtension }.map(\.standardizedFileURL)
        if let current = workspace?.url.standardizedFileURL, !urls.contains(where: { $0.path == current.path }) { urls.append(current) }
        games = urls.compactMap { url in
            guard let s = try? Workspace.open(at: url).settings() else { return nil }
            return GameEntry(name: s.game, url: url, folder: s.sourceRoots.first, watching: s.watching)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func setWatching(_ game: GameEntry, _ on: Bool) {
        attempt { try Workspace.open(at: game.url).changeSettings(by: .owner) { $0.watching = on } }
        findGames()
        permissionsVersion += 1
        if game.url.path == workspace?.url.standardizedFileURL.path { stopSyncing(); sync() }
    }

    func changeGameSettings(_ edit: (inout BoardCore.Settings) -> Void) {
        attempt { try workspace?.changeSettings(by: .owner, edit) }
        permissionsVersion += 1
        findGames()
    }

    func setSessionBranches(_ on: Bool) {
        changeGameSettings { $0.sessionBranches = on }
        stopSyncing(); sync()
    }

    /// Turning copies back on also makes the ones skipped while they were off.
    func setKeepLocked(_ on: Bool) {
        changeGameSettings { $0.keepLocked = on }
        guard on, let ws = workspace else { return }
        Task {
            let missed = await Task.detached(priority: .utility) { ws.keepEveryLockedOriginal() }.value
            if !missed.isEmpty { errorMessage = "Some locked originals can't be found, so they have no copy:\n" + missed.prefix(6).joined(separator: "\n") }
        }
    }

    func chooseSessionNotes() {
        let panel = NSOpenPanel()
        panel.message = "Choose the notes file your sessions write to."
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url { changeGameSettings { $0.sessionNotes = url.path } }
    }

    func chooseBoardsFolder() {
        let panel = NSOpenPanel()
        panel.message = "Where new boards are made and looked for. Boards you already have stay where they are."
        panel.canChooseFiles = false; panel.canChooseDirectories = true; panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            UserDefaults.standard.set(url.path, forKey: "boardsFolder")
            permissionsVersion += 1
            findGames()
        }
    }

    /// Every decision in the game files that isn't recorded, including ones you passed over before.
    func reviewOldFiles() {
        guard let ws = workspace else { return }
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try Sync.run(ws, write: false, everything: true) } }.value
            switch result {
            case .success(let report) where !report.review.decisions.isEmpty:
                oldDecisions = report.review
                NSApplication.shared.windows.first { $0.identifier?.rawValue == "main" }?.makeKeyAndOrderFront(nil)
            case .success: errorMessage = "Every decision in the game files is already on the board."
            case .failure(let error): errorMessage = "\(error)"
            }
        }
    }

    /// Asks for notification permission while in front so background alerts are ready when needed.
    func prepareNotifications() {
        guard options.syncs, NSApplication.shared.isActive,
              UserDefaults.standard.object(forKey: "notify") as? Bool ?? true else { return }
        #if DEBUG
        if ClickCheck.script != nil { return }
        #endif
        Task {
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            if settings.authorizationStatus == .notDetermined {
                _ = try? await center.requestAuthorization(options: [.alert])
            }
        }
    }

    /// Keeps the Dock badge true, and says so when something new needs you while you're elsewhere.
    func attention() {
        let count = needs.count + (newDecisions?.decisions.count ?? 0)
        NSApplication.shared.dockTile.badgeLabel = needsCount > 0 ? "\(needsCount)" : nil
        defer { lastAttention = count }
        guard let last = lastAttention, count > last, options.syncs, !NSApplication.shared.isActive,
              UserDefaults.standard.object(forKey: "notify") as? Bool ?? true else { return }
        let asked = needs.last.map { "\($0["askedBy"]?.stringValue ?? "A session"): \($0.title)" }
        let words = asked ?? "\(newDecisions?.decisions.count ?? 0) new decisions in your game files"
        let name = game
        Task {
            let center = UNUserNotificationCenter.current()
            let status = await center.notificationSettings().authorizationStatus
            if status == .notDetermined {
                guard (try? await center.requestAuthorization(options: [.alert])) == true else { return }
            } else if status != .authorized && status != .provisional {
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "\(name) needs you"
            content.body = words
            content.sound = nil
            try? await center.add(UNNotificationRequest(identifier: "needs-you", content: content, trigger: nil))
        }
    }

    /// Lets go of everything before another game takes its place.
    func close() {
        saveNote(undo: nil)
        rememberWindowView()
        stage = .welcome
        constellationCache = nil
        graphNeedIDsCache = nil
        aroundCache = nil
        outlineCache = nil
        graphSignature = 0
        stopWatching()
        stopSyncing()
        NSApplication.shared.dockTile.badgeLabel = nil
    }
}
