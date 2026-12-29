import BoardCore
import BoardImport
import SwiftUI

/// One thing a session is waiting on you for.
private struct NeedCard: View {
    @Environment(AppModel.self) private var model
    let need: Record

    private var ageDays: Int? { Library.ageDays(of: need) }
    private var isStale: Bool { Library.isStaleNeed(need) }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            icon
            copy.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            actions.layoutPriority(1)
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.10), radius: 7, y: 3)
        .overlay { if model.selection == need.id { RoundedRectangle(cornerRadius: 14).stroke(Theme.accent, lineWidth: 2).padding(-3) } }
        .overlay {
            if isStale && model.selection != need.id {
                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.accent.opacity(0.42), lineWidth: 1)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { model.selection = need.id }
    }

    private var icon: some View {
        Image(systemName: isStale ? "clock.badge.exclamationmark.fill" : "exclamationmark.circle.fill")
            .font(.system(size: 28)).foregroundStyle(Theme.accent)
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("NEEDS YOU").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.accentText).fixedSize()
                if let days = ageDays {
                    Text(isStale ? "OPEN \(days)D · STALE" : (days == 0 ? "TODAY" : "OPEN \(days)D"))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(isStale ? Theme.accentText : Color.secondary)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background((isStale ? Theme.accent : Color.primary).opacity(isStale ? 0.16 : 0.08), in: Capsule())
                        .fixedSize()
                }
            }
            Text(need.title).font(.system(size: 17, weight: .bold)).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            Text([need["text"]?.stringValue, need["askedBy"]?.stringValue.map { "from \($0)" }].compactMap { $0 }.joined(separator: " · "))
                .font(.system(size: 12.5)).foregroundStyle(.secondary).lineLimit(3).fixedSize(horizontal: false, vertical: true)
        }
        .frame(minWidth: 160, alignment: .leading)
    }

    @ViewBuilder private var actions: some View {
        if AppModel.webLink(need) != nil {
            Button("Open Page") { model.selection = need.id; model.openPage() }.buttonStyle(.borderedProminent).fixedSize()
        }
        Button("Resolve…") { model.selection = need.id; model.resolveRequest = need }
            .fixedSize().help("Answer this question (optionally record a decision) or mark it no longer needed.")
    }
}

/// At the top of Library: the two that have waited longest.
struct NeedsBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.newDecisions != nil { NewDecisionsCard() }
            if !model.staleNeeds.isEmpty {
                Label("\(model.staleNeeds.count) open question\(model.staleNeeds.count == 1 ? "" : "s") waiting more than \(Library.staleNeedDays) days", systemImage: "clock.badge.exclamationmark")
                    .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.accentText)
            }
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
                VStack(alignment: .leading, spacing: 12) {
                    if let status = model.lastSyncStatus, status.isStale() || (status.pending?.models ?? 0) > 0 {
                        syncNotice(status)
                    }
                    if !model.staleNeeds.isEmpty {
                        Label("\(model.staleNeeds.count) open question\(model.staleNeeds.count == 1 ? "" : "s") waiting more than \(Library.staleNeedDays) days", systemImage: "clock.badge.exclamationmark")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accentText)
                    }
                    if model.newDecisions != nil { NewDecisionsCard() }
                    ForEach(model.needs, id: \.id) { NeedCard(need: $0) }
                }.padding(24)
            }
        }
    }

    private func syncNotice(_ status: SyncStatus) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.secondary)
            Text("Last synced \(status.ageLabel())" + ((status.pending?.models ?? 0) > 0 ? " · \(status.pending!.models) 3D model\(status.pending!.models == 1 ? "" : "s") still waiting" : ""))
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
            Spacer()
        }
    }
}

/// Closing a question requires an answer (optionally recorded as a decision) or a reason it's no longer needed.
struct ResolveNeedSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    let need: Record

    @State private var mode = 0
    @State private var answer = ""
    @State private var reason = ""
    @State private var recordDecision = false
    @State private var decisionTitle = ""
    @State private var decisionStatus: Status = .chosen
    @State private var decisionTopic = "Other"
    @FocusState private var focused: Bool

    private var canSubmit: Bool {
        if mode == 0 {
            let hasAnswer = !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasTitle = !recordDecision || !decisionTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return hasAnswer && hasTitle
        }
        return !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("Resolve question").font(.system(size: 17, weight: .bold))
                    if let days = Library.ageDays(of: need), days >= Library.staleNeedDays {
                        Text("Open \(days)d · stale")
                            .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Theme.accentText)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Theme.accent.opacity(0.16), in: Capsule())
                    }
                }
                Text(need.title).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(3)
            }

            Picker("Resolution", selection: $mode) {
                Text("Answered").tag(0)
                Text("No longer needed").tag(1)
            }
            .pickerStyle(.segmented).labelsHidden()

            if mode == 0 {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your answer").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.secondary)
                    TextField("Write the answer so it isn't lost", text: $answer, axis: .vertical)
                        .textFieldStyle(.roundedBorder).lineLimit(2...5).focused($focused)
                }

                Toggle("Record this answer as a decision", isOn: $recordDecision)
                    .font(.system(size: 13, weight: .medium))

                if recordDecision {
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Decision title").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                            TextField("Short name for the decision", text: $decisionTitle).textFieldStyle(.roundedBorder)
                        }
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Status").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                                Picker("Status", selection: $decisionStatus) {
                                    Text("Chosen").tag(Status.chosen)
                                    Text("Locked").tag(Status.locked)
                                    Text("Candidate").tag(Status.candidate)
                                }.labelsHidden().fixedSize()
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Topic").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                                Picker("Topic", selection: $decisionTopic) {
                                    ForEach(Library.topicOrder, id: \.self) { Text($0).tag($0) }
                                }.labelsHidden().fixedSize()
                            }
                            Spacer(minLength: 0)
                        }
                        Text("Your answer above is saved as your exact words on the decision.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Why is this no longer needed?").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.secondary)
                    TextField("e.g. Replaced by the new winter plan", text: $reason, axis: .vertical)
                        .textFieldStyle(.roundedBorder).lineLimit(2...5).focused($focused)
                }
            }

            HStack {
                Spacer()
                Button("Cancel") { model.resolveRequest = nil }.keyboardShortcut(.cancelAction)
                Button(mode == 0 ? (recordDecision ? "Save & Record Decision" : "Save Answer") : "Mark Not Needed") { submit() }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(!canSubmit)
            }.padding(.top, 4)
        }
        .padding(22)
        .frame(width: 480)
        .onAppear {
            decisionTitle = need.title.trimmingCharacters(in: CharacterSet(charactersIn: "? ").union(.whitespacesAndNewlines))
            decisionTopic = need.topic ?? "Other"
            focused = true
        }
    }

    private func submit() {
        let trimmedAnswer = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        if mode == 0 {
            let spec: NeedDecisionSpec? = recordDecision
                ? NeedDecisionSpec(
                    title: decisionTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                    status: decisionStatus,
                    topic: decisionTopic,
                    page: need["page"]?.stringValue,
                    ownerSaid: decisionStatus == .candidate ? nil : trimmedAnswer
                )
                : nil
            model.resolve(need, resolution: .answered(trimmedAnswer), decision: spec, undo: model.canvasUndo ?? undo)
        } else {
            model.resolve(need, resolution: .notNeeded(trimmedReason), decision: nil, undo: model.canvasUndo ?? undo)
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
            .background(Theme.wall.opacity(0.84), in: Capsule())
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
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 16) {
                icon
                copy(count: count)
                Spacer(minLength: 8)
                reviewButton
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    icon
                    copy(count: count)
                }
                HStack {
                    Spacer()
                    reviewButton
                }
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.10), radius: 7, y: 3)
    }

    private var icon: some View {
        Image(systemName: "text.badge.checkmark").font(.system(size: 26)).foregroundStyle(Theme.accent)
    }

    private func copy(count: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("NEEDS YOU").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.accentText).fixedSize()
            Text("\(count) new decision\(count == 1 ? "" : "s") in your game files").font(.system(size: 17, weight: .bold)).fixedSize(horizontal: false, vertical: true)
            Text("Written in round notes and logs since you last looked. Nothing is recorded until you say.")
                .font(.system(size: 12.5)).foregroundStyle(.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .frame(minWidth: 160, alignment: .leading)
    }

    private var reviewButton: some View {
        Button("Review") { model.reviewingDecisions = true }.buttonStyle(.borderedProminent).fixedSize()
    }
}
