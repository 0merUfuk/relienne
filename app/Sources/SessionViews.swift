import BoardCore
import SwiftUI

/// One thing a session is waiting on you for.
private struct NeedCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    let need: Record

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Image(systemName: "exclamationmark.circle.fill").font(.system(size: 28)).foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 4) {
                Text("NEEDS YOU").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.accentText)
                Text(need.title).font(.system(size: 17, weight: .bold)).lineLimit(2)
                Text([need["text"]?.stringValue, need["askedBy"]?.stringValue.map { "from \($0)" }].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 12.5)).foregroundStyle(.secondary).lineLimit(3)
            }
            Spacer(minLength: 8)
            if AppModel.webLink(need) != nil {
                Button("Open Page") { model.selection = need.id; model.openPage() }.buttonStyle(.borderedProminent)
            }
            Button("Done") { model.resolve(need, undo: undo) }.help("You've dealt with this. ⌘Z brings it back.")
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.10), radius: 7, y: 3)
        .overlay { if model.selection == need.id { RoundedRectangle(cornerRadius: 14).stroke(Theme.accent, lineWidth: 2).padding(-3) } }
        .contentShape(Rectangle())
        .onTapGesture { model.selection = need.id }
    }
}

/// At the top of Library: the two that have waited longest.
struct NeedsBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.newDecisions != nil { NewDecisionsCard() }
            ForEach(model.needs.prefix(2), id: \.id) { NeedCard(need: $0) }
            if model.needs.count > 2 {
                Button("\(model.needs.count - 2) more in Needs You") { model.sidebar = .needsYou }.buttonStyle(.borderless)
            }
        }
        .padding(.bottom, 6)
    }
}

struct NeedsList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.needsCount == 0 {
            ContentUnavailableView("Nothing needs you", systemImage: "checkmark.circle",
                                   description: Text("When a session is waiting on you, it shows up here."))
        } else {
            ScrollView {
                VStack(spacing: 12) {
                    if model.newDecisions != nil { NewDecisionsCard() }
                    ForEach(model.needs, id: \.id) { NeedCard(need: $0) }
                }.padding(24)
            }
        }
    }
}

/// A session changed something: said once, quietly, with the way back.
struct NoticeBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let notice = model.notice {
            HStack(spacing: 12) {
                if let art = notice.item.flatMap({ model.library.all[$0] }).flatMap({ model.library.pictures(of: $0).first }) {
                    FilePicture(url: model.workspace?.thumbnailURL(of: art), side: 200).frame(width: 58, height: 36).clipShape(RoundedRectangle(cornerRadius: 6))
                } else {
                    Image(systemName: "bell").foregroundStyle(Theme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(notice.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(notice.detail).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: 360, alignment: .leading)
                Button("Show") { model.showNotice() }
                if let entry = notice.undo { Button("Undo") { model.undoSessionChange(entry) } }
                Button { model.notice = nil } label: { Image(systemName: "xmark") }.buttonStyle(.plain).foregroundStyle(.secondary).help("Dismiss").accessibilityLabel("Dismiss")
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .glassEffect(.regular, in: Capsule())
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

/// Nothing is overwritten: you see both and choose.
struct NoteConflictSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    let conflict: NoteConflict

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(conflict.theirs == nil ? "This note was removed while you were editing" : "This note changed while you were editing").font(.system(size: 16, weight: .bold))
            Text("\(conflict.who) saved a change while you were typing. Nothing has been overwritten.").font(.system(size: 12.5)).foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 12) {
                version("Yours", conflict.mine)
                if let theirs = conflict.theirs { version(conflict.who, theirs) }
            }
            HStack {
                if conflict.theirs != nil { Button("Keep Both") { model.settle(conflict, .both, undo: model.canvasUndo ?? undo) } }
                Spacer()
                Button(conflict.theirs == nil ? "Discard Mine" : "Use Theirs") { model.settle(conflict, .theirs, undo: model.canvasUndo ?? undo) }
                Button("Keep Mine") { model.settle(conflict, .mine, undo: model.canvasUndo ?? undo) }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(22).frame(width: 540)
        .interactiveDismissDisabled()
    }

    private func version(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
            ScrollView { Text(text).font(.system(size: 13)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .padding(12).frame(maxWidth: .infinity, minHeight: 100, maxHeight: 160, alignment: .topLeading)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }
}

/// Settings ▸ Agents: how sessions reach the board and what they may do.
struct AgentSettings: View {
    @Environment(AppModel.self) private var model

    private var installed: Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ["\(home)/.local/bin/canvas", "/usr/local/bin/canvas", "/opt/homebrew/bin/canvas"].contains { FileManager.default.isExecutableFile(atPath: $0) }
    }

    var body: some View {
        Form {
            Section("How sessions reach your board") {
                LabeledContent("canvas command") {
                    Label(installed ? "Installed" : "Not installed", systemImage: "circle.fill").labelStyle(StatusDot(on: installed))
                }
                LabeledContent {
                    Label("Not added", systemImage: "circle.fill").labelStyle(StatusDot(on: false))
                } label: { Text("MCP plug-in"); Text("Later, only if the command isn’t enough") }
                if let permissions = model.sessionPermissions {
                    Toggle("Sessions may add Needs You items", isOn: Binding(get: { permissions.sessionsMayAsk }, set: { model.setSessionsMayAsk($0) }))
                    Toggle(isOn: Binding(get: { permissions.sessionsMayLock }, set: { model.setSessionsMayLock($0) })) {
                        Text("Sessions may lock, quoting your words"); Text("Each lock appears in Activity with Undo")
                    }
                } else {
                    Text("Open a board to choose what sessions may do.").foregroundStyle(.secondary)
                }
            }
            Section {
                Text("canvas find --topic tower --status locked --json\ncanvas decide <id> --if-rev 3 --lock --owner-said \"Yes, lock them\" --page <url>\ncanvas need \"Slice review\" --page <url>\ncanvas help")
                    .font(.system(size: 11.5, design: .monospaced)).textSelection(.enabled)
            } header: { Text("Examples") } footer: {
                Text("These switches record what you allow. They aren't security: a program that edits the board's files directly can ignore them, and the board's health check reports it.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 620, height: 450)
        .tint(Theme.accent)
    }
}

private struct StatusDot: LabelStyle {
    let on: Bool
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            Circle().fill(on ? AnyShapeStyle(.green) : AnyShapeStyle(.tertiary)).frame(width: 8, height: 8)
            configuration.title.foregroundStyle(.secondary)
        }
    }
}

struct NewDecisionsCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let count = model.newDecisions?.decisions.count ?? 0
        HStack(alignment: .center, spacing: 16) {
            Image(systemName: "text.badge.checkmark").font(.system(size: 26)).foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 4) {
                Text("NEEDS YOU").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.accentText)
                Text("\(count) new decision\(count == 1 ? "" : "s") in your game files").font(.system(size: 17, weight: .bold))
                Text("Written in round notes and logs since you last looked. Nothing is recorded until you say.")
                    .font(.system(size: 12.5)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 8)
            Button("Review") { model.reviewingDecisions = true }.buttonStyle(.borderedProminent)
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.10), radius: 7, y: 3)
    }
}
