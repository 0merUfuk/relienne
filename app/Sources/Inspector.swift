import BoardCore
import SwiftUI

struct InspectorView: View {
    @Environment(AppModel.self) private var model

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
                    else { Text("Select something to see where it came from.").font(.system(size: 12.5)).foregroundStyle(.secondary) }
                }
                .padding(.horizontal, 16).padding(.bottom, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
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
            Text(record.title).font(.system(size: 20, weight: .bold)).padding(.top, 14).textSelection(.enabled)
            if record.type != .iteration && record.type != .note { Pin(status: record.status).padding(.top, 6) }
            if let quote = record["quote"]?.stringValue {
                Text("“\(quote)”").font(.system(size: 14)).padding(.top, 12).textSelection(.enabled)
                Text(["You", shortDay(record["decidedOn"]?.stringValue)].compactMap { $0 }.joined(separator: " · ")).font(Theme.fact).foregroundStyle(.tertiary).padding(.top, 4)
            }

            VStack(spacing: 0) {
                let rows = facts(pictures)
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(row.0).foregroundStyle(.secondary)
                        Spacer()
                        Text(row.1).fontWeight(.medium).multilineTextAlignment(.trailing).textSelection(.enabled)
                    }.font(.system(size: 12.5).monospacedDigit()).padding(.vertical, 8)
                    if i < rows.count - 1 { Divider() }
                }
            }
            .padding(.horizontal, 12).background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10)).padding(.top, 14)

            // One row when the labels fit, else one per line; they're never cut off.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons(pictures) }
                VStack(alignment: .leading, spacing: 8) { buttons(pictures) }
            }.controlSize(.small).padding(.top, 12)

            ConnectionList(record: record)

            if let text = record["text"]?.stringValue { note(record.type == .note ? "Note" : "Notes", text) }
            if let source = record["source"]?.objectValue, let text = source["text"]?.stringValue {
                note("Read from \(source["file"]?.stringValue ?? "old notes"), line \(source["line"]?.intValue ?? 0)",
                     text.replacingOccurrences(of: #"^\s*(?:[-*]\s+|#{1,6}\s+)"#, with: "", options: .regularExpression).replacingOccurrences(of: "**", with: ""))
            }
        }
    }

    @ViewBuilder private func buttons(_ pictures: [Record]) -> some View {
        if let round = roundID, model.library.all[round] != nil, model.openRound != round {
            Button("Open \(round)") { model.kind = .library; model.mode = .date; model.openRound = round }.fixedSize()
        }
        if AppModel.webLink(record) != nil { Button("Decision Page ↗") { model.openPage() }.fixedSize() }
        if !pictures.isEmpty { Button("Show in Finder") { model.revealSelection() }.fixedSize() }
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
            if let w = file["width"]?.intValue, let h = file["height"]?.intValue { rows.append(("Size", "\(w) × \(h)")) }
        } else if record.type != .note {
            rows.append(("Pictures", pictures.isEmpty ? "none named" : "\(pictures.count)"))
        }
        if record.type != .iteration {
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

private struct ActivityList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(model.activity, id: \.entry) { e in
                HStack(alignment: .top, spacing: 10) {
                    Circle().fill(e.role == "owner" ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.tertiary)).frame(width: 7, height: 7).padding(.top, 5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sentence(e)).font(.system(size: 12.5)).lineLimit(3)
                        Text(when(e.at)).font(Theme.fact).foregroundStyle(.tertiary)
                    }
                }.padding(.vertical, 9)
                Divider()
            }
            if model.activity.isEmpty { Text("No activity yet.").font(.system(size: 12.5)).foregroundStyle(.secondary) }
        }
    }

    private func sentence(_ e: ActivityEntry) -> String {
        let who = e.role == "owner" ? "You" : e.actor
        let title = e.after["title"]?.stringValue ?? ""
        let did: String = switch e.action {
        case "add decision": "added the decision"
        case "add art": "added the picture"
        case "add iteration": "added the round"
        case "add note": "added the note"
        case "new connection", "change connection", "remove connection": connection(e)
        case "edit note": "changed the note"
        case "restore note": "brought back the note"
        case "archive": e.after["type"]?.stringValue == "note" ? "removed the note" : "put away"
        case "new canvas": "made the canvas"
        case "rename canvas": "renamed a canvas to"
        case "remove canvas": "removed the canvas"
        case "mark locked": "locked"
        case "mark chosen": "marked as chosen"
        case "found another copy": "found another copy of"
        default: e.action
        }
        return "\(who) \(did) \(title)"
    }

    /// "connected A → B", read from the two ends of the line.
    private func connection(_ e: ActivityEntry) -> String {
        let name = { (key: String) in e.after[key]?.stringValue.flatMap { model.library.all[$0]?.title } ?? "something" }
        let did = e.action == "new connection" ? "connected" : e.action == "change connection" ? "changed the line from" : "removed the line from"
        return "\(did) \(name("from")) → \(name("to"))"
    }

    private func when(_ iso: String) -> String {
        guard let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(iso) else { return iso }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}
