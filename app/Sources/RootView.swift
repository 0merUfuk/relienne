import QuickLook
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("appearance") private var appearance = "system"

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
                    Text("Each one gets a saved preview. Locked ones also get a protected copy.").font(.system(size: 12)).foregroundStyle(.secondary)
                }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.wall)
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
        .preferredColorScheme(AppHost.colorScheme(for: appearance))
    }
}

struct LibraryWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    @AppStorage("appearance") private var appearance = "system"
    @State private var windowWidth: CGFloat = 1440
    @State private var detailWidth: CGFloat = 908
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    private var compactToolbar: Bool { windowWidth < 1040 || detailWidth < 680 }
    private var ultraCompactToolbar: Bool { windowWidth < 860 || detailWidth < 520 }
    private var resolvedScheme: ColorScheme? { AppHost.colorScheme(for: appearance) }

    var body: some View {
        @Bindable var model = model
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView()
                .applyScheme(resolvedScheme)
                .navigationSplitViewColumnWidth(min: 176, ideal: compactToolbar ? 190 : 232, max: 300)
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
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { detailWidth = $0 }
            .overlay { DropCover() }
            .dropDestination(for: URL.self) { urls, _ in
                let files = urls.filter(\.isFileURL)
                guard !files.isEmpty else { return false }
                model.addPictures(files, undo: model.canvasUndo)
                return true
            } isTargeted: { targeted in
                model.dropCount = targeted ? 1 : 0
            }
            .overlay(alignment: .bottom) { NoticeBar().padding(.horizontal, 14).padding(.bottom, model.kind == .canvas ? 74 : 18) }
            .inspector(isPresented: $model.showInspector) {
                InspectorView()
                    .applyScheme(resolvedScheme)
                    .inspectorColumnWidth(min: 245, ideal: compactToolbar ? 255 : 300, max: 420)
            }
            .navigationTitle(title)
            .navigationSubtitle(subtitle)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 8) {
                        if ultraCompactToolbar {
                            Picker("View", selection: $model.kind) {
                                ForEach(ViewKind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }
                            .pickerStyle(.menu).fixedSize()
                        } else {
                            ToolbarPillPicker("View", options: ViewKind.allCases, selection: $model.kind)
                        }
                        if model.kind == .canvas {
                            if compactToolbar {
                                Picker("Canvas", selection: $model.canvasMode) {
                                    ForEach(CanvasMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                                }
                                .pickerStyle(.menu).fixedSize()
                            } else {
                                ToolbarPillPicker("Canvas", options: CanvasMode.allCases, selection: $model.canvasMode)
                            }
                        }
                    }
                    .applyScheme(resolvedScheme)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { model.chooseAndAddPictures(undo: model.canvasUndo) } label: { Label("Add Pictures", systemImage: "plus") }
                        .help("Add pictures (⇧⌘A), or drop them on the window")
                        .applyScheme(resolvedScheme)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { model.showInspector.toggle() } label: { Label("Inspector", systemImage: "sidebar.right") }.help("Show or hide the inspector (⌥⌘I)")
                        .applyScheme(resolvedScheme)
                }
            }
            .searchable(text: $model.search, placement: .toolbar, prompt: "Search")
        }
        .applyScheme(resolvedScheme)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { windowWidth = $0 }
        .onChange(of: model.canvasFocus) { _, on in
            withAnimation(.smooth(duration: 0.2)) { columnVisibility = on ? .detailOnly : .all }
        }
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
        .sheet(item: $model.resolveRequest) { ResolveNeedSheet(need: $0) }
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

private struct ToolbarPillPicker<Option: RawRepresentable & Hashable>: View where Option.RawValue == String {
    @Environment(\.colorScheme) private var colorScheme
    let label: String
    let options: [Option]
    @Binding var selection: Option

    init(_ label: String, options: [Option], selection: Binding<Option>) {
        self.label = label
        self.options = options
        _selection = selection
    }

    var body: some View {
        let dark = colorScheme == .dark
        let activeInk = dark ? Color.white : Color.black
        let idleInk = dark ? Color.white.opacity(0.68) : Color.black.opacity(0.62)
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let active = selection == option
                Button {
                    selection = option
                } label: {
                    Text(option.rawValue)
                        .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? activeInk : idleInk)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(active ? Theme.pillActive : .clear, in: Capsule())
                        .overlay {
                            if active {
                                Capsule().strokeBorder((dark ? Color.white : Color.black).opacity(0.10), lineWidth: 0.5)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(3)
        .fixedSize()
        .background(Theme.wall.opacity(0.75), in: Capsule())
        .glassEffect(.regular, in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

private extension View {
    @ViewBuilder func applyScheme(_ scheme: ColorScheme?) -> some View {
        if let scheme {
            self.preferredColorScheme(scheme).environment(\.colorScheme, scheme)
        } else {
            self.preferredColorScheme(nil)
        }
    }
}
