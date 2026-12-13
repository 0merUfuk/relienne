import QuickLook
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            switch model.stage {
            case .welcome: WelcomeView()
            case .working(let message): ProgressView(message).controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.wall)
            case .review(let plan): ImportReviewView(plan: plan)
            case .importing(let done, let total):
                VStack(spacing: 14) {
                    ProgressView(value: Double(done), total: Double(max(total, 1))).frame(width: 340)
                    Text("Adding pictures · \(done) of \(total)").font(Theme.fact).foregroundStyle(.secondary)
                    Text("Each one gets a saved preview. Locked ones also get a protected copy.").font(.system(size: 12)).foregroundStyle(.tertiary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.wall)
            case .ready: LibraryWindow()
            }
        }
        .overlay {
            if model.preparing3D {
                HStack(spacing: 10) { ProgressView().controlSize(.small); Text("Preparing the 3D view…").font(.system(size: 13, weight: .medium)) }
                    .padding(.horizontal, 18).padding(.vertical, 12).background(.regularMaterial, in: Capsule()).shadow(radius: 10)
            }
        }
        .quickLookPreview($model.quickLook, in: model.quickLookItems)
        .alert("Relienne", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(model.errorMessage ?? "") }
    }
}

struct LibraryWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    @State private var compact = false

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            SidebarView().navigationSplitViewColumnWidth(min: 176, ideal: compact ? 190 : 232, max: 300)
        } detail: {
            Group {
                if model.kind == .canvas {
                    if model.canvasMode == .graph { GraphScreen() } else { CanvasScreen() }
                } else if model.kind == .purpose {
                    PurposeScreen()
                } else if model.sidebar == .needsYou && !model.searching {
                    NeedsList()
                } else {
                    LibraryContent()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.wall)
            .overlay { DropCover() }
            .dropDestination(for: URL.self) { urls, _ in
                let files = urls.filter(\.isFileURL)
                guard !files.isEmpty else { return false }
                model.addPictures(files, undo: model.canvasUndo)
                return true
            } isTargeted: { targeted in
                model.dropCount = targeted ? 1 : 0
            }
            .overlay(alignment: .bottom) { NoticeBar().padding(.bottom, model.kind == .canvas ? 74 : 18) }
            .inspector(isPresented: $model.showInspector) { InspectorView().inspectorColumnWidth(min: 245, ideal: compact ? 255 : 300, max: 420) }
            .navigationTitle(title)
            .navigationSubtitle(subtitle)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 12) {
                        Picker("View", selection: $model.kind) { ForEach(ViewKind.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                            .pickerStyle(.segmented).fixedSize()
                        if model.kind == .canvas {
                            let canvasPicker = Picker("Canvas", selection: $model.canvasMode) {
                                ForEach(CanvasMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }
                            if compact {
                                canvasPicker.pickerStyle(.menu).fixedSize()
                            } else {
                                canvasPicker.pickerStyle(.segmented).fixedSize()
                            }
                        }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { model.chooseAndAddPictures(undo: model.canvasUndo) } label: { Label("Add Pictures", systemImage: "plus") }
                        .help("Add pictures (⇧⌘A), or drop them on the window")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { model.showInspector.toggle() } label: { Label("Inspector", systemImage: "sidebar.right") }.help("Show or hide the inspector (⌥⌘I)")
                }
            }
            .searchable(text: $model.search, placement: .toolbar, prompt: "Search")
        }
        .onGeometryChange(for: Bool.self) { $0.size.width < 960 } action: { compact = $0 }
        .onChange(of: model.windowView) { _, _ in model.rememberWindowView() }
        // One Undo history for the whole window, so Edit ▸ Undo covers Library as well as Canvas.
        .onChange(of: undo, initial: true) { _, history in model.canvasUndo = history }
        .sheet(item: $model.noteConflict) { NoteConflictSheet(conflict: $0) }
        .sheet(item: $model.purposeNaming) { PurposeNameSheet(naming: $0) }
        .sheet(isPresented: $model.reviewingDecisions) { if let review = model.newDecisions { DecisionReviewSheet(plan: review) } }
        .sheet(isPresented: Binding(get: { model.oldDecisions != nil }, set: { if !$0 { model.oldDecisions = nil } })) {
            if let review = model.oldDecisions { DecisionReviewSheet(plan: review, old: true) }
        }
        .sheet(item: $model.lockRequest) { LockSheet(record: $0) }
        .sheet(item: $model.replaceRequest) { ReplaceSheet(record: $0) }
        .alert(model.unlockRequest.map { "Unlock “\($0.record.title)”?" } ?? "", isPresented: Binding(get: { model.unlockRequest != nil }, set: { if !$0 { model.unlockRequest = nil } }), presenting: model.unlockRequest) { request in
            Button("Unlock") { model.confirmUnlock(request) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("Sessions will no longer treat it as final. The history stays, and you can lock it again.") }
    }

    private var title: String {
        model.kind == .canvas || model.kind == .purpose || model.searching ? model.game : model.sidebar == .needsYou ? "Needs You" : model.openRound ?? model.topic ?? model.game
    }
    private var subtitle: String {
        if model.searching && model.kind != .canvas {
            // A round or look-alikes opened from the results has its own heading; the result count isn't about it.
            if let id = model.openRound, let round = model.library.all[id] { return round.title }
            if model.lookAlikeOf != nil { return "Looks like" }
            let count = model.library.results(topic: model.topic, search: model.search).count
            return "\(count) result\(count == 1 ? "" : "s")\(model.topic.map { " in \($0)" } ?? "")"
        }
        if model.kind == .purpose {
            let count = model.purposes.approaches.count
            return "\(count) approach\(count == 1 ? "" : "es") · \(model.purposes.unsorted().count) not sorted"
        }
        if model.kind == .canvas && model.canvasMode == .graph {
            let s = model.graph.summary
            return "\(s.pictures) pictures · \(s.rounds) rounds · \(s.decisions) decisions"
        }
        if model.kind == .canvas {
            guard let board = model.board else { return "No canvases yet" }
            let count = model.cardsInOrder.count
            return count == 0 ? "\(board.title) · empty" : "\(board.title) · \(count) on this canvas"
        }
        if model.sidebar == .needsYou { return model.needsCount == 0 ? "Nothing waiting" : "\(model.needsCount) waiting" }
        if let id = model.openRound, let round = model.library.all[id] { return round.title }
        let decided = model.library.decided(topic: model.topic)
        return "\(decided.filter { $0.status == .locked }.count) locked · \(decided.filter { $0.status == .chosen }.count) chosen"
    }
}
