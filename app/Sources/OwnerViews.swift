import BoardCore
import SwiftUI

/// "Drop to add 3 pictures": covers the window while files are over it.
struct DropCover: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.dropCount > 0 {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(Theme.wall.opacity(0.9))
                RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2.5, dash: [9, 6]))
                VStack(spacing: 9) {
                    Image(systemName: "square.and.arrow.down").font(.system(size: 36)).foregroundStyle(Theme.accent)
                    Text(model.dropCount == 1 ? "Drop to add pictures" : "Drop to add \(model.dropCount) pictures").font(.system(size: 21, weight: .bold))
                    Text(model.kind == .canvas ? "They arrive as candidates and land on this canvas. The originals stay where they are."
                                                : "They arrive as candidates. The originals stay where they are.")
                        .font(.system(size: 13)).foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }
}

/// The items of the status menu, also used in a card's right-click menu.
struct StatusItems: View {
    @Environment(AppModel.self) private var model
    let record: Record

    var body: some View {
        item("Candidate", .candidate, on: record.status == .candidate || record.status == nil)
        item("Chosen", .chosen, on: record.status == .chosen)
        Button { model.requestLock(record) } label: {
            if record.status == .locked { Label("Locked", systemImage: "checkmark") } else { Text("Lock…") }
        }.disabled(record.status == .locked)
        Divider()
        Button("Replace With Another…") { model.selection = record.id; model.replaceRequest = record }
        Button("Archive") { model.archive(record) }
    }

    private func item(_ title: String, _ status: Status, on: Bool) -> some View {
        Button { model.chooseStatus(record, status) } label: { if on { Label(title, systemImage: "checkmark") } else { Text(title) } }
    }
}

/// The status mark in the side panel; click it to change.
struct StatusMenu: View {
    let record: Record

    var body: some View {
        Menu { StatusItems(record: record) } label: { Pin(status: record.status) }
            .menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize()
            .help("Change the status")
    }
}

/// Locking asks first: sessions treat a locked thing as final.
struct LockSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let record: Record
    @State private var why = ""
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                if let art = model.library.pictures(of: record).first {
                    FilePicture(url: model.workspace?.thumbnailURL(of: art), side: 320).frame(width: 96, height: 62).clipShape(RoundedRectangle(cornerRadius: 7))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Lock “\(record.title)”?").font(.system(size: 16, weight: .bold)).lineLimit(2)
                    Text("Sessions will treat it as final.").font(.system(size: 12.5)).foregroundStyle(.secondary)
                }
            }
            Text("A protected copy of the original is kept with the board. You can unlock it later; the history stays.")
                .font(.system(size: 12.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            Text("Why (optional)").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary).padding(.top, 14).padding(.bottom, 5)
            TextField("Add a few words for later", text: $why)
                .textFieldStyle(.roundedBorder).focused($typing).onSubmit(lock)
            HStack {
                Spacer()
                Button("Cancel") { model.lockRequest = nil }.keyboardShortcut(.cancelAction)
                Button("Lock", action: lock).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }.padding(.top, 18)
        }
        .padding(22).frame(width: 430)
        .onAppear { typing = true }
    }

    private func lock() {
        model.lockRequest = nil
        model.setStatus(record, .locked, why: why)
    }
}

/// Pick the one that takes over.
struct ReplaceSheet: View {
    @Environment(AppModel.self) private var model
    let record: Record
    @State private var search = ""

    private var choices: [Record] {
        let all = model.library.decided() + model.library.candidates()
        let q = search.trimmingCharacters(in: .whitespaces)
        return all.filter { $0.id != record.id && ($0.topic ?? "Other") == (record.topic ?? "Other") && (q.isEmpty || $0.title.localizedCaseInsensitiveContains(q)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Replace “\(record.title)” with…").font(.system(size: 16, weight: .bold)).lineLimit(2)
            Text("The one you pick stays. This one is put aside as replaced, and a line records which took over.").font(.system(size: 12.5)).foregroundStyle(.secondary)
            TextField("Search \(record.topic ?? "Other")", text: $search).textFieldStyle(.roundedBorder)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(choices, id: \.id) { other in
                        Button { model.replace(record, with: other) } label: {
                            HStack(spacing: 10) {
                                TrayThumb(record: other).allowsHitTesting(false)
                                Text(other.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                                Spacer(minLength: 0)
                                Pin(status: other.status)
                            }.padding(.vertical, 4).padding(.horizontal, 6).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                    if choices.isEmpty { Text("Nothing else in this topic.").font(.system(size: 12.5)).foregroundStyle(.secondary).padding(8) }
                }
            }
            .frame(height: 260)
            HStack { Spacer(); Button("Cancel") { model.replaceRequest = nil }.keyboardShortcut(.cancelAction) }
        }
        .padding(22).frame(width: 460)
    }
}

/// So a record can drive a sheet.
extension Record: @retroactive Identifiable {}
