import BoardCore
import SwiftUI

struct SettingsTabs: View {
    @AppStorage("appearance") private var appearance = "system"

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { GeneralSettings() }
            Tab("Games", systemImage: "gamecontroller") { GameSettings() }
            Tab("Agents", systemImage: "terminal") { AgentSettings() }
        }
        .tint(Theme.accent)
        .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
    }
}

private struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("notify") private var notify = true

    var body: some View {
        Form {
            Section {
                Picker("Appearance", selection: $appearance) {
                    Text("System").tag("system"); Text("Light").tag("light"); Text("Dark").tag("dark")
                }
                .onChange(of: appearance) { AppHost.applyAppearance() }
                Toggle(isOn: $notify) { Text("Tell me when something needs me"); Text("A notification while you're in another app") }
                    .onChange(of: notify) { _, on in if on { model.prepareNotifications() } }
            }
            Section {
                LabeledContent {
                    Button("Change…") { model.chooseBoardsFolder() }
                } label: {
                    Text("Where boards are kept")
                    Text((model.boardsFolder.path as NSString).abbreviatingWithTildeInPath)
                }
                .id(model.permissionsVersion)
                if let settings = model.sessionPermissions {
                    Toggle(isOn: Binding(get: { settings.keepLocked }, set: { model.setKeepLocked($0) })) {
                        Text("Keep a copy of every locked original"); Text("So a locked picture survives if its file is moved")
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 620, height: 450)
    }
}

private struct GameSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section("Games") {
                ForEach(model.games) { game in
                    Toggle(isOn: Binding(get: { game.watching }, set: { model.setWatching(game, $0) })) {
                        Text(game.name)
                        Text(game.folder.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? "no game folder")
                        Text(game.watching ? "Watching" : "Paused")
                    }
                }
                Button("Add Game…") { model.host?.addGame() }
            }
            if let settings = model.sessionPermissions {
                Section(settings.game) {
                    Toggle("Also look in session branches for art", isOn: Binding(get: { settings.sessionBranches }, set: { model.setSessionBranches($0) }))
                    LabeledContent {
                        HStack {
                            if settings.sessionNotes != nil { Button("Remove") { model.changeGameSettings { $0.sessionNotes = nil } } }
                            Button(settings.sessionNotes == nil ? "Choose…" : "Change…") { model.chooseSessionNotes() }
                        }
                    } label: {
                        Text("Session notes shown in Activity")
                        Text(settings.sessionNotes.map { ($0 as NSString).lastPathComponent } ?? "none")
                    }
                    LabeledContent {
                        Button("Review…") { model.reviewOldFiles() }
                    } label: { Text("Import from old files"); Text("Decisions in the game files that aren't on the board") }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 620, height: 450)
        .onAppear { model.findGames() }
    }
}
