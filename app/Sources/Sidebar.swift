import BoardCore
import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    static let symbols = ["Environment": "sun.max", "Tower": "building.2", "Platform": "rectangle.split.3x1", "Tools": "wrench.and.screwdriver",
                          "HUD & UI": "macwindow", "Characters": "person", "Other": "square.stack"]

    var body: some View {
        @Bindable var model = model
        List(selection: $model.sidebar) {
            Label("Needs You", systemImage: "exclamationmark.circle")
                .badge(model.needsCount)
                .tag(SidebarChoice.needsYou)
                .help(model.staleNeeds.isEmpty ? "Questions and decisions waiting for you" : "\(model.staleNeeds.count) open question\(model.staleNeeds.count == 1 ? "" : "s") waiting more than \(Library.staleNeedDays) days")
            Label("Everything", systemImage: "square.grid.2x2").badge(model.library.decided().count).tag(SidebarChoice.everything)
            Section("Topics") {
                ForEach(model.library.topics(), id: \.name) { topic in
                    Label(topic.name, systemImage: Self.symbols[topic.name] ?? "square.stack").badge(topic.decided).tag(SidebarChoice.topic(topic.name))
                }
            }
        }
        .safeAreaInset(edge: .bottom) { GameList() }
    }
}

/// The games, with the one on screen marked. Click another to switch.
private struct GameList: View {
    @Environment(AppModel.self) private var model
    @State private var hoveredID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
            VStack(alignment: .leading, spacing: 2) {
                Text("Games").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).padding(.horizontal, 8).padding(.bottom, 2)
                ForEach(model.games) { game in
                    let current = game.url.path == model.workspace?.url.standardizedFileURL.path
                    Button { model.host?.open(game.url) } label: {
                        row(current ? "gamecontroller.fill" : "gamecontroller", game.name, current, hovered: hoveredID == game.id)
                    }
                    .onHover { hoveredID = $0 ? game.id : (hoveredID == game.id ? nil : hoveredID) }
                    .help(current ? game.name : "Switch to \(game.name)")
                }
                Button { model.host?.addGame() } label: {
                    row("plus", "Add Game…", false, hovered: hoveredID == "__add__")
                }
                .onHover { hoveredID = $0 ? "__add__" : (hoveredID == "__add__" ? nil : hoveredID) }
            }
            .buttonStyle(.plain).font(.system(size: 12.5)).padding(.horizontal, 10).padding(.vertical, 10)
        }
        .background(.bar)
    }

    private func row(_ symbol: String, _ name: String, _ current: Bool, hovered: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(current ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.secondary)).frame(width: 18)
            Text(name).lineLimit(1).fontWeight(current ? .semibold : .regular)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(Color.primary.opacity(current ? 0.09 : hovered ? 0.05 : 0), in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }
}
