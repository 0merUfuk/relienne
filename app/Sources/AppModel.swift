import AppKit
import BoardCore
import BoardImport
import SwiftUI

enum SidebarChoice: Hashable { case needsYou, everything, topic(String) }
enum LibraryMode: String, CaseIterable, Codable { case topic = "By Topic", date = "By Date" }
enum ViewKind: String, CaseIterable, Codable { case library = "Library", purpose = "Purpose", canvas = "Canvas" }
/// Inside Canvas: the spatial studio wall, or the web connections explorer.
enum CanvasMode: String, CaseIterable, Codable {
    case layouts = "Studio Wall", graph = "Connections"

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "Connections", "Graph": self = .graph
        default: self = .layouts
        }
    }
}

struct WindowView: Codable, Equatable {
    var kind: ViewKind
    var canvas: CanvasMode
    var library: LibraryMode
    var showInspector: Bool
}

/// Which picture of the board the Graph shows. Auto follows what is selected or filtered; the others are the owner's override.
enum GraphLook: String, CaseIterable { case auto = "Auto", overview = "Overview", around = "Around it", outline = "Outline" }

enum Stage {
    case welcome
    case working(String)
    case review(ImportPlan)
    case importing(Int, Int)
    case ready
}

@MainActor @Observable
final class AppModel {
    var stage: Stage = .welcome
    private(set) var workspace: Workspace?
    private(set) var game = ""
    private(set) var library = Library()
    private(set) var activity: [ActivityEntry] = []
    /// Pictures whose original can't be found right now.
    private(set) var moved: Set<String> = []

    var sidebar: SidebarChoice? = .everything {
        didSet {
            openRound = nil; lookAlikeOf = nil
            if sidebar != oldValue {
                aroundOverride = nil
                if sidebar == .needsYou {
                    if kind != .library { kind = .library }
                    if !search.isEmpty { search = "" }
                }
            }
        }
    }
    var kind: ViewKind = .library {
        didSet {
            if kind == .purpose && oldValue != .purpose && !search.isEmpty {
                search = ""
            }
            if kind != .canvas && canvasFocus { setCanvasFocus(false) }
        }
    }
    var canvasMode: CanvasMode = .layouts {
        didSet {
            if canvasMode != .layouts && canvasFocus { setCanvasFocus(false) }
        }
    }
    // The graph. See AppModel+Graph.swift.
    var graph = BoardGraph(items: [], links: [])
    /// Where each dot sits, in layout units (canvas points = × GraphLayout.worldScale).
    var graphPositions: [String: CGPoint] = [:]
    var graphView: CanvasView?
    /// The owner panned or zoomed the whole-board view. Until then it stays fitted when the room for it changes.
    @ObservationIgnored var graphMoved = false
    var graphHover: String?
    /// A line dragged from one dot onto another, waiting for its words.
    var graphLinkBox: GraphLinkBox?
    var graphToast: GraphToast?
    var graphLook: GraphLook = .auto { didSet { if graphLook != oldValue { aroundOverride = nil } } }
    /// Pan and zoom the owner did inside Around it. Cleared whenever the middle thing changes.
    var aroundOverride: CanvasView?
    @ObservationIgnored var constellationCache: (signature: Int, layout: ConstellationLayout)?
    @ObservationIgnored var graphNeedIDsCache: (key: [String], ids: Set<String>)?
    @ObservationIgnored var aroundCache: (key: String, layout: AroundLayout?)?
    @ObservationIgnored var outlineCache: (key: String, layout: OutlineLayout?)?
    var arranging = false
    var graphRoundSize: [String: Int] = [:]
    @ObservationIgnored var graphSignature = 0
    @ObservationIgnored var graphLayoutNumber = 0
    var mode: LibraryMode = .topic
    /// The thing the inspector shows, shared by Library and Canvas. Choosing something outside a group of cards ends the group.
    var selection: String? {
        didSet {
            if let selection { fresh.remove(selection) }
            if let selection, !marked.contains(selection) { marked = [] }
            if selection != nil { selectedFrame = nil; selectedLink = nil }
            if selection != oldValue { aroundOverride = nil }
        }
    }
    /// Two or more cards selected together on a canvas, in the order they were picked.
    var marked: [String] = []
    var selectedFrame: String?
    var selectedLink: String?
    var openRound: String?
    /// Typing starts a fresh look: whatever was opened from the last results is closed.
    var search = "" {
        didSet {
            if search != oldValue {
                openRound = nil; lookAlikeOf = nil; showTextures = false
                if searching {
                    if kind == .purpose { kind = .library }
                    if kind == .library && sidebar == .needsYou { sidebar = .everything }
                }
            }
        }
    }
    var searching: Bool { !Search.words(search).isEmpty }
    var showTextures = false
    /// The picture whose look-alikes are on screen.
    var lookAlikeOf: String?
    /// How each picture looks, worked out the first time it's asked for. `looksReady` counts when more arrive.
    @ObservationIgnored var looks: [String: PictureLook] = [:]
    var looksReady = 0

    // Purpose. See AppModel+Purpose.swift.
    var purposes = PurposeTree()
    var purposeJob: String?
    var purposePart: String?
    var purposeApproach: String?
    var purposeShowsUnsorted = false
    var purposeNaming: PurposeNaming?
    var showCandidates = false
    var showInspector = true
    var inspectorTab = 0
    var quickLook: URL?
    var preparing3D = false
    var quickLookItems: [URL] = []
    var errorMessage: String?
    /// The order cards appear on screen, so the arrow keys can step through them.
    var visibleOrder: [String] = []
    var wallFocusRequest = 0

    var editingTextInWindow: Bool { NSApp.keyWindow?.firstResponder is NSTextView }

    func focusWall(selecting id: String) {
        if NSApp.keyWindow?.firstResponder is NSTextView { NSApp.keyWindow?.makeFirstResponder(nil) }
        selection = id
        wallFocusRequest += 1
    }

    // Canvas. See AppModel+Canvas.swift.
    var boards: [Record] = []
    /// Every canvas's cards: board id, then item id.
    var layouts: [String: [String: CardState]] = [:]
    var boardID: String?
    /// When each card was last put down ("board/item"), so the one you touched last lies on top.
    var touched: [String: String] = [:]
    /// Where each canvas is scrolled and zoomed to, while the app is open.
    var canvasViews: [String: CanvasView] = [:]
    var canvasSize: CGSize = .zero
    var studioChrome = UserDefaults.standard.object(forKey: "canvasMinimal") as? Bool ?? true {
        didSet { UserDefaults.standard.set(studioChrome, forKey: "canvasMinimal") }
    }
    var canvasSnap = UserDefaults.standard.object(forKey: "canvasSnap") as? Bool ?? true {
        didSet { UserDefaults.standard.set(canvasSnap, forKey: "canvasSnap") }
    }
    var showMinimap = UserDefaults.standard.object(forKey: "canvasMinimap") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showMinimap, forKey: "canvasMinimap") }
    }
    var sharpCorners = UserDefaults.standard.object(forKey: "canvasSharp") as? Bool ?? true {
        didSet { UserDefaults.standard.set(sharpCorners, forKey: "canvasSharp") }
    }
    var valueCheck = false
    var canvasFocus = false
    @ObservationIgnored var inspectorBeforeFocus = true
    var renaming: String?
    var frameLayouts: [String: [String: FrameState]] = [:]
    var links: [String: LinkState] = [:]
    var renamingFrame: String?
    var noteDraft: NoteDraft?
    var linkBox: LinkBox?
    var noteConflict: NoteConflict?

    // Your own changes to pictures and decisions. See AppModel+Owner.swift.
    var lockRequest: Record?
    var unlockRequest: UnlockRequest?
    var replaceRequest: Record?
    var resolveRequest: Record?
    /// How many files are being dragged over the window; zero when none are.
    var dropCount = 0

    // Sessions. See AppModel+Sessions.swift.
    var notice: Notice?
    @ObservationIgnored var noticeShown = 0
    /// Things sessions added or decided since you opened the app, until you've looked at them.
    var fresh: Set<String> = []
    /// Session changes that can still be taken back.
    var undoable: Set<String> = []
    var permissionsVersion = 0
    @ObservationIgnored var seenEntries: Set<String>?
    @ObservationIgnored var noticeBatch: [ActivityEntry] = []
    @ObservationIgnored private var watcher: BoardWatcher?

    // Keeping up with the game folders. See AppModel+Sync.swift.
    /// Decisions found in the game files that the owner hasn't looked at.
    var newDecisions: ImportPlan?
    var reviewingDecisions = false
    var lastSyncStatus: SyncStatus?
    @ObservationIgnored var syncing = false
    @ObservationIgnored var syncAgain = false
    @ObservationIgnored var folderWatcher: BoardWatcher?
    @ObservationIgnored var watchedFolders: [URL] = []
    @ObservationIgnored var syncClock: Task<Void, Never>?
    @ObservationIgnored private var readNumber = 0
    /// The canvas window's Undo history, so menu commands can be undone like everything else.
    @ObservationIgnored weak var canvasUndo: UndoManager?

    let options: LaunchOptions
    /// Set while adding another game: the board to go back to.
    @ObservationIgnored var cameFrom: URL?
    @ObservationIgnored weak var host: AppHost?
    var games: [GameEntry] = []
    /// Decisions from the game files the owner asked to go through again.
    var oldDecisions: ImportPlan?
    @ObservationIgnored var lastAttention: Int?

    init(options: LaunchOptions = .fromCommandLine(), board: URL? = nil, adding from: URL? = nil) {
        self.options = options
        if let from { cameFrom = from; findGames(); return }
        let remembered = board ?? options.board ?? UserDefaults.standard.string(forKey: "board").map { URL(fileURLWithPath: $0) }
        if let remembered, FileManager.default.fileExists(atPath: remembered.appendingPathComponent("manifest.json").path) { open(remembered) }
        else { findGames() }
    }

    func stopWatching() { watcher?.stop(); watcher = nil }

    var suggestedGame: URL? { options.game }
    var topic: String? { if case .topic(let t) = sidebar { t } else { nil } }
    var selected: Record? { selection.flatMap { library.all[$0] } }
    var windowView: WindowView {
        WindowView(kind: kind, canvas: canvasMode, library: mode, showInspector: showInspector)
    }

    private func viewKey(_ board: URL) -> String {
        "windowView." + board.standardizedFileURL.path
    }

    func rememberWindowView() {
        guard let board = workspace?.url, let data = try? JSONEncoder().encode(windowView) else { return }
        UserDefaults.standard.set(data, forKey: viewKey(board))
    }

    // MARK: open and reload

    func open(_ board: URL) {
        do {
            let ws = try Workspace.open(at: board)
            workspace = ws; game = try ws.settings().game; stage = .ready
            if options.board == nil { UserDefaults.standard.set(board.path, forKey: "board") }
            if let data = UserDefaults.standard.data(forKey: viewKey(board)),
               let view = try? JSONDecoder().decode(WindowView.self, from: data) {
                kind = view.kind
                canvasMode = view.canvas
                mode = view.library
                showInspector = view.showInspector
            }
            seenEntries = nil; fresh = []; notice = nil
            constellationCache = nil; graphNeedIDsCache = nil; aroundCache = nil; outlineCache = nil; graphSignature = 0
            watcher?.stop()
            looks = [:]
            watcher = BoardWatcher([board]) { [weak self] in self?.reload() }
            stopSyncing()
            findGames()
            prepareNotifications()
            reload(thenSync: true)
        } catch { errorMessage = "\(error)"; stage = .welcome }
    }

    /// Reads the board again: when it opens, whenever its files change, with ⌘R and when the app comes to the front.
    func reload(thenSync: Bool = false) {
        guard let ws = workspace, case .ready = stage else { return }
        readNumber += 1
        let mine = readNumber
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> (Library, [ActivityEntry], Set<String>, Set<String>, BoardGraph, PurposeTree)? in
                guard let items = try? ws.find(Query(includeArchived: true)) else { return nil }
                let moved = Set(items.filter { $0.type == .art && !ws.originalLooksPresent($0) }.map(\.id))
                // Your own card and frame moves would bury everything else; a session's are worth seeing.
                let log = ((try? ws.activity()) ?? []).filter { $0.role == "session" || !($0.path.contains("/place/") || $0.path.contains("/frames/")) }
                let recent = Array(log.suffix(300).reversed())
                let undoable = Set(recent.filter { e in (e.role == "session" || e.action == "archive") && Ref(path: e.path).flatMap { try? ws.read($0) }?.rev == e.toRev }.map(\.entry))
                let library = Library(items)
                let purposes = PurposeTree(ws.purposes(), jobOrder: (try? ws.settings().jobs) ?? [], library: library)
                return (library, recent, moved, undoable, BoardGraph(items: items, links: ws.links()), purposes)
            }.value
            // A newer read, or a change of your own, has overtaken this one.
            guard case .ready = stage else { return }
            guard mine == readNumber else { if thenSync { reload(thenSync: true) }; return }
            guard let result else { errorMessage = "The board couldn't be read."; return }
            let first = library.all.isEmpty
            (library, activity, moved, undoable, graph, purposes) = result
            lastSyncStatus = Sync.status(ws)
            arrangeGraph()
            loadCanvases()
            attention()
            // Pick something on the first read; later, keep "nothing selected" if that's what it was.
            if (first && selection == nil) || selection.map({ library.all[$0] == nil || library.all[$0]?.isArchived == true }) == true {
                selection = first ? library.decided().first?.id : nil
            }
            // A note you're writing was taken away: settle it now, while your words are still here.
            if let draft = noteDraft, !draft.isNew, cards[draft.id] == nil || library.all[draft.id]?.isArchived != false { saveNote(undo: canvasUndo) }
            noticeSessionChanges()
            if thenSync { sync() }
        }
    }

    func refreshActivity() { reload() }

    /// Reads a few things again, so a change shows at once without reading the whole board.
    func readAgain(_ ids: [String]) {
        guard let ws = workspace, !ids.isEmpty else { return }
        readNumber += 1
        var all = library.all
        for id in ids { all[id] = try? ws.item(id) }
        library = Library(Array(all.values))
    }

    /// Runs a save and shows why if it was refused.
    @discardableResult
    func attempt(_ work: () throws -> Void) -> Bool {
        do { try work(); return true } catch {
            // Said the way you'd say it, not the way the board reports it.
            if case CoreError.stale = error { errorMessage = "Someone else changed this just a moment ago. It's up to date now; try again." }
            else { errorMessage = "\(error)" }
            return false
        }
    }

    // MARK: first run and import

    func scan(_ gameFolder: URL) {
        stage = .working("Reading your game folder. Nothing is changed.")
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<ImportPlan, Error> in
                Result { try Scanner.scan(Scanner.sources(forGame: gameFolder)) }
            }.value
            switch result {
            case .success(let plan) where !plan.iterations.isEmpty:
                pendingGame = gameFolder; stage = .review(plan)
            case .success:
                errorMessage = "I didn't find any rounds in a gen-contents folder there."; stage = .welcome
            case .failure(let error):
                errorMessage = "\(error)"; stage = .welcome
            }
        }
    }
    private var pendingGame: URL?

    static func gameName(_ folder: URL) -> String {
        folder.lastPathComponent.split(separator: "-").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }

    /// Runs only after the owner presses Import.
    func apply(_ plan: ImportPlan, _ choice: ImportChoice) {
        guard let gameFolder = pendingGame else { return }
        let name = Self.gameName(gameFolder)
        // A test copy imports into the board it was given; another game gets its own beside it.
        let asked = options.board.flatMap { cameFrom == nil && !FileManager.default.fileExists(atPath: $0.appendingPathComponent("manifest.json").path) ? $0 : nil }
        let board = asked ?? boardsFolder.appendingPathComponent("\(name).\(Product.packageExtension)")
        stage = .importing(0, 1)
        let progress: @Sendable (Int, Int) -> Void = { [weak self] done, total in
            if done % 5 == 0 || done == total { Task { @MainActor in if case .importing = self?.stage { self?.stage = .importing(done, total) } } }
        }
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<ImportReport, Error> in
                Result {
                    let ws: Workspace
                    if FileManager.default.fileExists(atPath: board.appendingPathComponent("manifest.json").path) {
                        ws = try Workspace.open(at: board)
                        let source = gameFolder.resolvingSymlinksInPath().standardizedFileURL.path
                        let roots = try ws.settings().sourceRoots.map {
                            URL(fileURLWithPath: $0).resolvingSymlinksInPath().standardizedFileURL.path
                        }
                        guard roots.contains(source) else {
                            throw CoreError.invalid("A board named \(name) already belongs to a different game folder. Choose a game with a different name.")
                        }
                    } else {
                        ws = try Workspace.create(at: board, game: name, sourceRoots: [gameFolder.path])
                    }
                    return Importer.apply(plan, choice: choice, to: ws, progress: progress)
                }
            }.value
            switch result {
            case .success(let report):
                cameFrom = nil
                open(board)
                if !report.problems.isEmpty {
                    errorMessage = "Imported, but \(report.problems.count) things couldn't be saved:\n" + report.problems.prefix(6).joined(separator: "\n")
                }
            case .failure(let error):
                errorMessage = "\(error)"; stage = .review(plan)
            }
        }
    }

    // MARK: pictures

    /// The pictures behind a record, as files to show: the original, else the protected copy, else the saved preview.
    func files(of record: Record) -> [(art: Record, url: URL)] {
        guard let ws = workspace else { return [] }
        return library.pictures(of: record).compactMap { art in
            // Quick Look can't read model files, so inside a round or decision a model shows its still.
            if record.type != .art && Media.of(art) == .model { return ws.thumbnailURL(of: art).map { (art, $0) } }
            switch ws.original(of: art) {
            case .original(let u), .kept(let u): return (art, u)
            case .missing: return ws.thumbnailURL(of: art).map { (art, $0) }
            }
        }
    }

    func toggleQuickLook() {
        if quickLook != nil { quickLook = nil; return }
        guard let record = selected else { return }
        if record.type == .art && Media.of(record) == .model { return open3D(record) }
        quickLookItems = files(of: record).map(\.url)
        quickLook = quickLookItems.first
    }

    /// Makes a 3D view of the model you can turn (kept in the Mac's cache), then shows it.
    private func open3D(_ art: Record) {
        guard !preparing3D, let ws = workspace, let source = files(of: art).first?.url,
              let print = art["files"]?.arrayValue?.first?.objectValue?["fingerprint"]?.stringValue else { return }
        let folder = Self.threeDFolder.appendingPathComponent(String(print.prefix(20)))
        let view = folder.appendingPathComponent((source.lastPathComponent as NSString).deletingPathExtension + ".usdz")
        let still = ws.thumbnailURL(of: art)
        func show(_ url: URL) { quickLookItems = [url]; quickLook = url }
        if FileManager.default.fileExists(atPath: view.path) { return show(view) }
        // Without the file or Blender, the still is all there is to show.
        guard source != still, let blender = Blender.installed() else { if let still { show(still) }; return }
        preparing3D = true
        Task {
            let made = await Task.detached(priority: .userInitiated) { () -> Bool in
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let part = folder.appendingPathComponent("part.usdz")
                guard (try? blender.export(source, to: part)) != nil else { return false }
                return (try? FileManager.default.moveItem(at: part, to: view)) != nil
            }.value
            preparing3D = false
            guard selection == art.id else { return }
            if made { show(view) } else if let still { show(still) }
        }
    }

    func revealSelection() {
        guard let record = selected, let first = files(of: record).first else { return }
        NSWorkspace.shared.activateFileViewerSelecting([first.url])
    }

    /// Board files can be written by agents, so only secure web links are ever opened.
    static func webLink(_ record: Record?) -> URL? {
        guard let s = record?["page"]?.stringValue, let u = URL(string: s), u.scheme == "https", u.host != nil else { return nil }
        return u
    }
    func openPage() { if let u = Self.webLink(selected) { NSWorkspace.shared.open(u) } }

    /// Copies a concise reference block (game, id, status, round, file path, purpose, CLI command) for pasting into a game chat.
    func copyForChat(_ target: Record? = nil) {
        guard let record = target ?? selected else { return }
        let text = chatSummary(for: record)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        show(Notice(id: "copied-\(record.id)", title: "Copied for chat", detail: record.title, item: nil, undo: nil))
    }

    func chatSummary(for record: Record) -> String {
        var lines: [String] = []
        let status = record.status?.rawValue ?? record.type?.rawValue ?? "item"
        lines.append("[\(game)] \(record.title) (\(status)) — \(record.id)")
        let round = record["iteration"]?.stringValue ?? library.pictures(of: record).first?["iteration"]?.stringValue
        let meta = [round.map { "Round: \($0)" }, record.topic.map { "Topic: \($0)" }].compactMap { $0 }
        if !meta.isEmpty { lines.append(meta.joined(separator: " · ")) }
        if let first = files(of: record).first {
            let note = workspace.map { ws in
                switch ws.original(of: first.art) {
                case .original: ""
                case .kept: " (protected copy)"
                case .missing: " (saved preview)"
                }
            } ?? ""
            lines.append("File: \(first.url.path)\(note)")
        }
        if record.type == .art {
            let paths = purposes.paths(containing: record).map {
                "\(PurposeTree.job($0) ?? "") → \(PurposeTree.part($0)) → \($0.title)"
            }
            if !paths.isEmpty { lines.append("Purpose: " + paths.joined(separator: "; ")) }
        }
        if let page = Self.webLink(record) { lines.append("Page: \(page.absoluteString)") }
        lines.append("CLI: canvas get \(record.id) --game \"\(game)\" --json")
        return lines.joined(separator: "\n")
    }

    /// Called when the cards on screen change, so the inspector never shows something that isn't there.
    func show(_ ids: [String]) {
        visibleOrder = ids
        selection = library.selection(keeping: selection, among: ids)
    }

    func step(_ offset: Int) {
        guard !visibleOrder.isEmpty else { return }
        let i = selection.flatMap { visibleOrder.firstIndex(of: $0) } ?? 0
        selection = visibleOrder[min(max(i + offset, 0), visibleOrder.count - 1)]
    }
}

/// `--board <folder>` opens a particular board; `--game <folder>` suggests a game on first run.
struct LaunchOptions: Sendable {
    var board: URL?
    var game: URL?
    /// Off for scripted checks, which need a board that holds still.
    var syncs = true
    static func fromCommandLine(_ args: [String] = CommandLine.arguments) -> LaunchOptions {
        func value(_ flag: String) -> URL? {
            guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
            return URL(fileURLWithPath: (args[i + 1] as NSString).expandingTildeInPath)
        }
        return LaunchOptions(board: value("--board"), game: value("--game"),
                             syncs: !["--no-sync", "--click-script", "--snapshot"].contains(where: args.contains))
    }
}
