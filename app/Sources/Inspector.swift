import BoardCore
import BoardImport
import SwiftUI

struct InspectorView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("appearance") private var appearance = "system"

    private var resolvedScheme: ColorScheme? { AppHost.colorScheme(for: appearance) }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            Picker("Inspector", selection: $model.inspectorTab) { Text("Info").tag(0); Text("Activity").tag(1) }
                .pickerStyle(.segmented).labelsHidden().fixedSize().padding(.vertical, 10)
            ScrollView {
                Group {
                    if model.inspectorTab == 1 { ActivityList() }
                    else if model.kind == .canvas && model.marked.count > 1 { GroupInfo() }
                    else if model.kind == .canvas && model.selected == nil && model.board != nil { CanvasInfo() }
                    else if let record = model.selected { Info(record: record).id(record.id) }
                    else {
                        Text("Select something to see where it came from.")
                            .font(.system(size: 12.5)).foregroundStyle(.secondary).padding(.top, 8)
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(ForceColorScheme(scheme: resolvedScheme))
            }
        }
        .modifier(ForceColorScheme(scheme: resolvedScheme))
    }
}

private struct ForceColorScheme: ViewModifier {
    let scheme: ColorScheme?
    @ViewBuilder func body(content: Content) -> some View {
        if let scheme {
            content.preferredColorScheme(scheme).environment(\.colorScheme, scheme)
        } else {
            content
        }
    }
}

private struct Info: View {
    @Environment(AppModel.self) private var model
    let record: Record
    @State private var shown = 0

    var body: some View {
        let pictures = model.library.pictures(of: record)
        VStack(alignment: .leading, spacing: 0) {
            if !pictures.isEmpty {
                let art = pictures[min(shown, pictures.count - 1)]
                FilePicture(url: model.workspace?.thumbnailURL(of: art), fit: true)
                    .aspectRatio(16.0 / 10.0, contentMode: .fit)
                    .overlay(alignment: .topTrailing) { MediaMark(art: art) }
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .onTapGesture { model.toggleQuickLook() }
                    .help("Quick Look (Space)")
                if pictures.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(Array(pictures.enumerated()), id: \.element.id) { i, p in
                                FilePicture(url: model.workspace?.thumbnailURL(of: p), side: 200).frame(width: 60, height: 38)
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                                    .overlay { if i == shown { RoundedRectangle(cornerRadius: 7).stroke(Theme.accent, lineWidth: 2).padding(-3) } }
                                    .onTapGesture { shown = i }.help(p.title)
                            }
                        }.padding(4)
                    }.padding(.top, 8)
                }
            }
            if record.type == .art { VersionStrip(art: record) }
            Text(record.title).font(.system(size: 20, weight: .bold)).padding(.top, 14).textSelection(.enabled)
            if record.type == .need {
                HStack(spacing: 8) {
                    Text("\(record["askedBy"]?.stringValue ?? "A session") is waiting on you").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.accentText)
                    if let days = Library.ageDays(of: record), !record.isArchived {
                        Text(days >= Library.staleNeedDays ? "Open \(days)d · stale" : (days == 0 ? "Today" : "Open \(days)d"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(days >= Library.staleNeedDays ? Theme.accentText : Color.secondary)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background((days >= Library.staleNeedDays ? Theme.accent : Color.primary).opacity(0.12), in: Capsule())
                    }
                }.padding(.top, 6)
            } else if record.type == .art || record.type == .decision { StatusMenu(record: record).padding(.top, 6) }
            if let quote = record["quote"]?.stringValue {
                Text("“\(quote)”").font(.system(size: 14)).padding(.top, 12).textSelection(.enabled)
                Text(["You", shortDay(record["decidedOn"]?.stringValue)].compactMap { $0 }.joined(separator: " · ")).font(Theme.fact).foregroundStyle(.tertiary).padding(.top, 4)
            }

            if !facts(pictures).isEmpty { VStack(spacing: 0) {
                let rows = facts(pictures)
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(row.0).foregroundStyle(.secondary).fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 8)
                        Text(row.1).fontWeight(.medium).multilineTextAlignment(.trailing).textSelection(.enabled)
                    }.font(.system(size: 12.5).monospacedDigit()).padding(.vertical, 8)
                    if i < rows.count - 1 { Divider() }
                }
            }
            .padding(.horizontal, 12).background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10)).padding(.top, 14) }

            // One row when the labels fit, else one per line; they're never cut off.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons(pictures) }
                VStack(alignment: .leading, spacing: 8) { buttons(pictures) }
            }.controlSize(.small).padding(.top, 12)

            if record.type == .art { UsedFor(art: record) }

            ConnectionList(record: record)

            if let text = record["text"]?.stringValue, record.type != .iteration { note(record.type == .note ? "Note" : "Notes", text) }
            if let answer = record["answer"]?.stringValue { note("Answer", answer) }
            if let reason = record["notNeeded"]?.stringValue { note("No longer needed", reason) }
            if let decisionID = record["decisionId"]?.stringValue, model.library.all[decisionID] != nil {
                Button("Open Decision →") { model.selection = decisionID }.controlSize(.small).padding(.top, 8)
            }
            if let needID = record["fromNeed"]?.stringValue, let origin = model.library.all[needID] {
                note("Answered question", origin.title)
            }
            if let round = roundID, record.type != .note && record.type != .need {
                RoundAbout(round: round, summary: record.type == .iteration ? record["text"]?.stringValue : nil,
                           hasOwnPage: AppModel.webLink(record) != nil, dated: record["date"] != nil).id(round)
            }
            if let source = record["source"]?.objectValue, let text = source["text"]?.stringValue {
                note("Read from \(source["file"]?.stringValue ?? "old notes"), line \(source["line"]?.intValue ?? 0)",
                     text.replacingOccurrences(of: #"^\s*(?:[-*]\s+|#{1,6}\s+)"#, with: "", options: .regularExpression).replacingOccurrences(of: "**", with: ""))
            }
        }
    }

    @ViewBuilder private func buttons(_ pictures: [Record]) -> some View {
        if let art = pictures.first {
            if let round = roundID, model.library.all[round] != nil, model.openRound != round {
                Button("Same Round") { model.showRound(of: art) }.fixedSize().help("Everything made in \(round)")
            }
            Button("Looks Like This") { model.showLookAlikes(of: art) }.fixedSize()
        } else if let round = roundID, model.library.all[round] != nil, model.openRound != round {
            Button("Open \(round)") { model.kind = .library; model.openRound = round }.fixedSize()
        }
        if AppModel.webLink(record) != nil { Button("Decision Page ↗") { model.openPage() }.fixedSize() }
        if !pictures.isEmpty { Button("Show in Finder") { model.revealSelection() }.fixedSize() }
        Button("Copy for Chat") { model.copyForChat(record) }.fixedSize()
    }

    private var roundID: String? { record["iteration"]?.stringValue ?? model.library.pictures(of: record).first?["iteration"]?.stringValue }

    private func facts(_ pictures: [Record]) -> [(String, String)] {
        var rows: [(String, String)] = []
        if let round = roundID { rows.append(("Round", round)) }
        if let day = shortDay(record["decidedOn"]?.stringValue) { rows.append(("Decided", day)) }
        if let day = shortDay(record["date"]?.stringValue) { rows.append(("Made", day)) }
        if let topic = record.topic { rows.append(("Topic", topic)) }
        if record.type == .art, let file = record["files"]?.arrayValue?.first?.objectValue {
            rows.append(("File", file["name"]?.stringValue ?? ""))
            switch Media.of(record) {
            case .model: rows.append(("Kind", "3D model"))
            case .video: rows.append(("Kind", "Video · " + MediaMark.length(Media.seconds(of: record)))); fallthrough
            case .picture: if let w = file["width"]?.intValue, let h = file["height"]?.intValue { rows.append(("Size", "\(w) × \(h)")) }
            }
        } else if record.type != .note && record.type != .need {
            rows.append(("Pictures", pictures.isEmpty ? "none named" : "\(pictures.count)"))
        }
        if record.type != .iteration && record.type != .need {
            let on = model.canvases(showing: record.id)
            rows.append(("On canvases", on.isEmpty ? "none yet" : on.joined(separator: " · ")))
        }
        if !pictures.isEmpty { rows.append(("Original", pictures.contains { model.moved.contains($0.id) } ? "moved" : "in place")) }
        return rows
    }

    private func note(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
            Text(text).font(.system(size: 11.5)).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
        .padding(11).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10)).padding(.top, 12)
    }
}

/// What the round's own files say: when, who, with what, what it cost, its notes and prompt.
private struct RoundAbout: View {
    @Environment(AppModel.self) private var model
    let round: String
    let summary: String?
    let hasOwnPage: Bool
    let dated: Bool
    @State private var details: RoundDetails?
    @State private var looked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let d = details {
                let rows = rows(d)
                if !rows.isEmpty || d.notes != nil || d.prompt != nil || d.page != nil {
                    Text("About \(round)").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary).padding(.bottom, 6)
                }
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.0).font(.system(size: 11)).foregroundStyle(.tertiary)
                        Text(row.1).font(.system(size: 12)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }.padding(.bottom, 6)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        if let page = d.page, !hasOwnPage { Button("Comparison Page ↗") { NSWorkspace.shared.open(page) }.fixedSize() }
                        Button("Open Folder") { NSWorkspace.shared.activateFileViewerSelecting([d.folder]) }.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        if let page = d.page, !hasOwnPage { Button("Comparison Page ↗") { NSWorkspace.shared.open(page) }.fixedSize() }
                        Button("Open Folder") { NSWorkspace.shared.activateFileViewerSelecting([d.folder]) }.fixedSize()
                    }
                }.controlSize(.small).padding(.top, 2)
                if let notes = d.notes { long("Notes", notes) }
                if let prompt = d.prompt { long("Prompt", prompt) }
            } else if looked, let summary {
                Text("Notes").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary).padding(.bottom, 5)
                Text(summary).font(.system(size: 11.5)).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(details != nil || summary != nil ? 11 : 0)
        .background(Color.primary.opacity(details != nil || summary != nil ? 0.05 : 0), in: RoundedRectangle(cornerRadius: 10))
        .padding(.top, 12)
        .task {
            // The files of the round's pictures say which folder it lives in.
            let arts = model.library.all[round].map { model.library.pictures(of: $0) } ?? []
            let paths = arts.flatMap { $0["files"]?.arrayValue?.first?.objectValue?["paths"]?.arrayValue?.compactMap(\.stringValue) ?? [] }
            let round = round
            details = await Task.detached(priority: .userInitiated) {
                RoundDetails.folder(of: round, near: paths).map(RoundDetails.read(folder:))
            }.value
            looked = true
        }
    }

    private func rows(_ d: RoundDetails) -> [(String, String)] {
        [("Made", dated ? nil : shortDay(d.date)), ("Made by", d.madeBy), ("Model", d.model), ("Made with", d.method), ("Cost", d.cost)]
            .compactMap { name, value in value.map { (name, $0) } }
    }

    private func long(_ title: String, _ text: String) -> some View {
        DisclosureGroup {
            Text(text).font(.system(size: 11.5)).foregroundStyle(.secondary).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 5)
        } label: { Text(title).font(.system(size: 12, weight: .medium)) }
        .padding(.top, 9)
    }
}

private struct ActivityList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let words = model.words
        LazyVStack(alignment: .leading, spacing: 0) {
            SessionNotesList()
            ForEach(model.activity, id: \.entry) { e in
                HStack(alignment: .top, spacing: 10) {
                    Circle().fill(e.role == "owner" ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.tertiary)).frame(width: 7, height: 7).padding(.top, 5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(words.sentence(e)).font(.system(size: 12.5)).lineLimit(3)
                        // The words a session quoted, so you can see whether you really said them.
                        if e.role == "session", let said = e.ownerSaid {
                            Text("Quoting you: “\(said)”").font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(4).textSelection(.enabled)
                        }
                        Text(when(e.at)).font(Theme.fact).foregroundStyle(.tertiary)
                    }
                    Spacer(minLength: 0)
                    if model.undoable.contains(e.entry) {
                        Button("Undo") { model.undoSessionChange(e.entry) }.controlSize(.small)
                            .help("Take back this change by \(e.actor)")
                    }
                }.padding(.vertical, 9)
                Divider()
            }
            if model.activity.isEmpty { Text("No activity yet.").font(.system(size: 12.5)).foregroundStyle(.secondary) }
        }
    }

    private func when(_ iso: String) -> String {
        guard let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(iso) else { return iso }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}

/// The other versions of a picture, which the grids fold into one tile.
private struct VersionStrip: View {
    @Environment(AppModel.self) private var model
    let art: Record

    var body: some View {
        let versions = model.library.versions(of: art).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        if versions.count > 1 {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(versions.count) versions").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(versions, id: \.id) { v in
                            FilePicture(url: model.workspace?.thumbnailURL(of: v), side: 200).frame(width: 60, height: 38)
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                                .overlay { if v.id == art.id { RoundedRectangle(cornerRadius: 7).stroke(Theme.accent, lineWidth: 2).padding(-3) } }
                                .onTapGesture { model.selection = v.id }.help(v.title)
                        }
                    }.padding(4)
                }
            }.padding(.top, 8)
        }
    }
}

/// Reading from a picture up to what it's for.
private struct UsedFor: View {
    @Environment(AppModel.self) private var model
    let art: Record

    var body: some View {
        let paths = model.purposes.paths(containing: art)
        if !model.purposes.approaches.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("Used for").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
                    Spacer()
                    Menu { PurposeMoveItems(art: art) } label: { Image(systemName: "ellipsis.circle") }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Change what this picture is for")
                }
                if paths.isEmpty { Text("Not sorted yet").font(.system(size: 11.5)).foregroundStyle(.secondary) }
                ForEach(paths, id: \.id) { approach in
                    Button { model.openPurpose(approach) } label: {
                        Text("\(PurposeTree.job(approach) ?? "") → \(PurposeTree.part(approach)) → \(approach.title)")
                            .font(.system(size: 12, weight: .medium)).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    }.buttonStyle(.plain).foregroundStyle(Theme.accentText)
                }
            }
            .padding(11).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10)).padding(.top, 12)
        }
    }
}

/// The latest lines sessions wrote to each other, when a notes file is chosen for this game.
private struct SessionNotesList: View {
    @Environment(AppModel.self) private var model
    @State private var lines: [SessionNotes.Line] = []
    @State private var open = true

    var body: some View {
        let file = model.sessionPermissions?.sessionNotes
        VStack(alignment: .leading, spacing: 0) {
            if file != nil && !lines.isEmpty {
                DisclosureGroup(isExpanded: $open) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.text).font(.system(size: 12)).lineLimit(4).textSelection(.enabled).help(line.text)
                            Text(shortDay(line.date) ?? line.date).font(Theme.fact).foregroundStyle(.tertiary)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
                    }
                } label: { Text("Session notes").font(.system(size: 12, weight: .semibold)) }
                Divider().padding(.vertical, 6)
            }
        }
        .task(id: "\(file ?? "")|\(model.activity.first?.entry ?? "")") {
            guard let file else { lines = []; return }
            lines = await Task.detached { SessionNotes.latest(in: URL(fileURLWithPath: file), limit: 8) }.value
        }
    }
}
