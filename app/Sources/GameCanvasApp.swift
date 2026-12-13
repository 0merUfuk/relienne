import SwiftUI

@main
struct GameCanvasApp: App {
    @State private var host = AppHost()
    private let savedWindowFrame = UserDefaults.standard.string(forKey: "NSWindow Frame main")
    private var model: AppModel { host.model }

    var body: some Scene {
        Window("Relienne", id: "main") {
            RootView()
                .environment(model)
                .id(ObjectIdentifier(model))
                .frame(minWidth: 800, minHeight: 520)
                .background(RestoreWindow(savedFrame: savedWindowFrame))
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.findGames(); model.reload(); model.sync(); model.prepareNotifications() }
                #if DEBUG
                .task { await Snapshot.run(model) }
                .task {
                    // A game switch replaces the root view while the check is still running.
                    if ClickCheck.script != nil { Task { await ClickCheck.run(model) } }
                }
                #endif
        }
        .defaultSize(width: 1440, height: 900)
        .windowResizability(.contentMinSize)
        .commands {
            SidebarCommands()
            CommandGroup(before: .sidebar) {
                Button("Library") { model.kind = .library }.keyboardShortcut("1")
                Button("Canvas") { model.kind = .canvas }.keyboardShortcut("2")
                Button("Purpose") { model.kind = .purpose }.keyboardShortcut("3")
                Divider()
                Button("By Topic") { model.kind = .library; model.mode = .topic; model.openRound = nil }.keyboardShortcut("1", modifiers: [.control, .command])
                Button("By Date") { model.kind = .library; model.mode = .date }.keyboardShortcut("2", modifiers: [.control, .command])
                Toggle("Show Candidates", isOn: Binding(get: { model.showCandidates }, set: { model.showCandidates = $0 })).keyboardShortcut("c", modifiers: [.shift, .command])
                Divider()
                Button(model.showInspector ? "Hide Inspector" : "Show Inspector") { model.showInspector.toggle() }.keyboardShortcut("i", modifiers: [.option, .command])
                Button("Activity") { model.showInspector = true; model.inspectorTab = 1 }.keyboardShortcut("a", modifiers: [.option, .command])
                Divider()
                Button("Zoom to Fit") { model.zoomToFit() }.keyboardShortcut("0").disabled(model.kind != .canvas)
                Button("Zoom In") { model.zoom(to: model.canvasView.zoom * 1.25) }.keyboardShortcut("+").disabled(model.kind != .canvas)
                Button("Zoom Out") { model.zoom(to: model.canvasView.zoom / 1.25) }.keyboardShortcut("-").disabled(model.kind != .canvas)
                Button("Actual Size") { model.zoom(to: 1) }.keyboardShortcut("0", modifiers: [.option, .command]).disabled(model.kind != .canvas)
                Divider()
                Button("Quick Look") { model.toggleQuickLook() }.keyboardShortcut("y").disabled(model.selected == nil)
                Button("Open Decision Page") { model.openPage() }.keyboardShortcut("o").disabled(AppModel.webLink(model.selected) == nil)
                Button("Show in Finder") { model.revealSelection() }.keyboardShortcut("r", modifiers: [.shift, .command]).disabled(model.selected == nil)
                Button("Copy for Chat") { model.copyForChat() }.keyboardShortcut("c", modifiers: [.option, .command]).disabled(model.selected == nil)
                Button("Reload") { model.reload(); model.sync() }.keyboardShortcut("r")
                Divider()
            }
            CommandMenu("Canvas") {
                Button("New Canvas") { model.kind = .canvas; model.newCanvas() }.disabled(model.workspace == nil)
                Button("New Note") { model.newNote() }.keyboardShortcut("n", modifiers: [.shift, .command]).disabled(model.kind != .canvas || model.board == nil)
                Divider()
                Button("Group in a Frame") { model.groupInFrame(undo: model.canvasUndo) }.keyboardShortcut("g").disabled(model.kind != .canvas || model.selectedCards.isEmpty)
                Button("Connect") { model.connectSelected() }.keyboardShortcut("l").disabled(model.kind != .canvas || model.selectedCards.count != 2)
                Button("Tidy Selection") { model.tidySelected(undo: model.canvasUndo) }.keyboardShortcut("t", modifiers: [.control, .command]).disabled(model.kind != .canvas || model.selectedCards.count < 2)
                Divider()
                Button("Remove from Canvas") { model.removeSelected(undo: model.canvasUndo) }.disabled(model.kind != .canvas || (model.selectedCards.isEmpty && model.selectedFrame == nil && model.selectedLink == nil))
            }
            CommandGroup(replacing: .newItem) {
                Button("Add Pictures…") { model.chooseAndAddPictures(undo: model.canvasUndo) }.keyboardShortcut("a", modifiers: [.shift, .command]).disabled(model.workspace == nil)
                Divider()
                Button("Lock…") { if let record = model.selected { model.requestLock(record) } }.keyboardShortcut("l", modifiers: [.shift, .command])
                    .disabled(!(model.selected.map { ($0.type == .art || $0.type == .decision) && $0.status != .locked } ?? false))
            }
        }

        SwiftUI.Settings { SettingsTabs().environment(model).id(ObjectIdentifier(model)) }
    }
}
