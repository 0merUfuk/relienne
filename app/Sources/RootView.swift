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
        .quickLookPreview($model.quickLook, in: model.quickLookItems)
        .alert("Game Canvas", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(model.errorMessage ?? "") }
    }
}

struct LibraryWindow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            SidebarView().navigationSplitViewColumnWidth(min: 190, ideal: 232, max: 300)
        } detail: {
            Group {
                if model.kind == .canvas {
                    CanvasScreen()
                } else if model.sidebar == .needsYou {
                    NeedsList()
                } else {
                    LibraryContent()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.wall)
            .overlay(alignment: .bottom) { NoticeBar().padding(.bottom, model.kind == .canvas ? 74 : 18) }
            .inspector(isPresented: $model.showInspector) { InspectorView().inspectorColumnWidth(min: 270, ideal: 300, max: 420) }
            .navigationTitle(title)
            .navigationSubtitle(subtitle)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("View", selection: $model.kind) { ForEach(ViewKind.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented).fixedSize()
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { model.showInspector.toggle() } label: { Label("Inspector", systemImage: "sidebar.right") }.help("Show or hide the inspector (⌥⌘I)")
                }
            }
            .searchable(text: $model.search, placement: .toolbar, prompt: "Search")
        }
        .sheet(item: $model.noteConflict) { NoteConflictSheet(conflict: $0) }
    }

    private var title: String {
        model.kind == .canvas ? model.game : model.sidebar == .needsYou ? "Needs You" : model.openRound ?? model.topic ?? model.game
    }
    private var subtitle: String {
        if model.kind == .canvas {
            guard let board = model.board else { return "No canvases yet" }
            let count = model.cardsInOrder.count
            return count == 0 ? "\(board.title) · empty" : "\(board.title) · \(count) on this canvas"
        }
        if model.sidebar == .needsYou { return model.needs.isEmpty ? "Nothing waiting" : "\(model.needs.count) waiting" }
        if let id = model.openRound, let round = model.library.all[id] { return round.title }
        let decided = model.library.decided(topic: model.topic)
        return "\(decided.filter { $0.status == .locked }.count) locked · \(decided.filter { $0.status == .chosen }.count) chosen"
    }
}
