import BoardCore
import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    static let symbols = ["Environment": "sun.max", "Tower": "building.2", "Platform": "rectangle.split.3x1", "Tools": "wrench.and.screwdriver",
                          "HUD & UI": "macwindow", "Characters": "person", "Other": "square.stack"]

    var body: some View {
        @Bindable var model = model
        List(selection: $model.sidebar) {
            Label("Needs You", systemImage: "exclamationmark.circle").badge(model.needs.count).tag(SidebarChoice.needsYou)
            Label("Everything", systemImage: "square.grid.2x2").badge(model.library.decided().count).tag(SidebarChoice.everything)
            Section("Topics") {
                ForEach(model.library.topics(), id: \.name) { topic in
                    Label(topic.name, systemImage: Self.symbols[topic.name] ?? "square.stack").badge(topic.decided).tag(SidebarChoice.topic(topic.name))
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 8) {
                Image(systemName: "gamecontroller").foregroundStyle(.secondary)
                Text(model.game).lineLimit(1)
                Spacer()
            }.font(.system(size: 12.5)).padding(.horizontal, 18).padding(.vertical, 12)
        }
    }
}
