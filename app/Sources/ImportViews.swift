import BoardCore
import BoardImport
import SwiftUI
import UniformTypeIdentifiers

struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @State private var found: [URL] = []
    @State private var chosen: URL?

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "rectangle.on.rectangle.angled").font(.system(size: 30)).foregroundStyle(Theme.accent)
                .frame(width: 66, height: 66).background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
            Text(model.cameFrom == nil ? "Add your first game" : "Add a game").font(.system(size: 28, weight: .bold)).padding(.top, 18)
            Text("Relienne keeps its own board file. Your game folders are only read.").foregroundStyle(.secondary).padding(.top, 8)
            if !found.isEmpty {
                List(found, id: \.self, selection: $chosen) { folder in
                    HStack {
                        Image(systemName: chosen == folder ? "checkmark.circle.fill" : "circle").foregroundStyle(chosen == folder ? Theme.accent : Color.secondary)
                        Text(AppModel.gameName(folder)).fontWeight(.medium)
                        Spacer()
                        Text((folder.path as NSString).abbreviatingWithTildeInPath).font(Theme.fact).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.middle)
                    }.padding(.vertical, 5).tag(folder)
                }
                .scrollContentBackground(.hidden).background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
                .frame(width: 600, height: min(CGFloat(found.count) * 40 + 24, 220)).padding(.top, 24)
            }
            Text("or drop a game folder anywhere in this window").font(.system(size: 12)).foregroundStyle(.tertiary).padding(.top, 14)
            HStack {
                if let back = model.cameFrom { Button("Cancel") { model.host?.open(back) }.keyboardShortcut(.cancelAction) }
                Button("Choose Folder…") { choose() }
                Button("Continue") { if let chosen { model.scan(chosen) } }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(chosen == nil)
            }.controlSize(.large).padding(.top, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.wall)
        .dropDestination(for: URL.self) { urls, _ in
            guard let folder = urls.first(where: { $0.hasDirectoryPath }) else { return false }
            model.scan(folder); return true
        }
        .task {
            let taken = Set(model.games.compactMap { $0.folder.map { URL(fileURLWithPath: $0).standardizedFileURL.path } })
            found = await Task.detached { Self.discover() }.value.filter { !taken.contains($0.path) }
            if let suggested = model.suggestedGame?.standardizedFileURL {
                if !found.contains(where: { $0.path == suggested.path }) { found.insert(suggested, at: 0) }
                chosen = found.first { $0.path == suggested.path }
            } else { chosen = found.first }
        }
    }

    private func choose() {
        let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.message = "Choose a game folder that has a gen-contents folder inside."
        if panel.runModal() == .OK, let url = panel.url { model.scan(url) }
    }

    /// Game folders in the usual places: any folder with a gen-contents folder in it.
    nonisolated static func discover() -> [URL] {
        let fm = FileManager.default
        let repositories = fm.homeDirectoryForCurrentUser.appendingPathComponent("Repositories")
        func folders(_ u: URL) -> [URL] {
            (try? fm.contentsOfDirectory(at: u, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]))?.filter(\.hasDirectoryPath) ?? []
        }
        let candidates = folders(repositories).flatMap { [$0] + folders($0.appendingPathComponent("games")) }
        return candidates.filter { fm.fileExists(atPath: $0.appendingPathComponent("gen-contents").path) }
            .map(\.standardizedFileURL).sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}

struct ImportReviewView: View {
    @Environment(AppModel.self) private var model
    let plan: ImportPlan
    @State private var ticked: [String: Status] = [:]
    @State private var tab = 0
    @State private var includeOlder = true

    private var list: [DecisionPlan] { plan.decisions.filter { $0.isClear == (tab == 0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Check what I found").font(.system(size: 28, weight: .bold))
            Text("Read from your rounds and decision logs. Nothing is saved until you press Import.").foregroundStyle(.secondary).padding(.top, 6)
            Text("Ticked: records that name their pictures, and locks. A choice from an old log may have been replaced since, so tick the ones that still hold.")
                .font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 4)
            HStack {
                Picker("Show", selection: $tab) {
                    Text("Clear · \(plan.decisions.filter(\.isClear).count)").tag(0)
                    Text("Needs your eye · \(plan.decisions.filter { !$0.isClear }.count)").tag(1)
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
                Spacer()
                Button("Tick All Here") { for d in list where ticked[d.id] == nil { ticked[d.id] = d.status } }
                Button("Untick All Here") { for d in list { ticked[d.id] = nil } }
            }.padding(.top, 16).padding(.bottom, 8)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(list) { d in
                        DecisionRow(plan: plan, decision: d, ticked: $ticked)
                        Divider()
                    }
                    if list.isEmpty { Text("Nothing here.").foregroundStyle(.secondary).padding(.top, 40) }
                }
            }

            Divider()
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Toggle("Include rounds 7–81, from before the rebuild", isOn: $includeOlder)
                    Text("\(plan.iterations.count) rounds and \(plan.pictureCount) pictures were found; pictures arrive as candidates. Left out: \(plan.iterations.reduce(0) { $0 + $1.skippedInSubfolders }) in subfolders and \(plan.placeholders) placeholder files.")
                        .font(Theme.fact).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Back") { model.stage = .welcome }
                Button("Import with \(ticked.count) Decisions") { model.apply(plan, ImportChoice(decisions: ticked, includeIterationsBelow: includeOlder)) }
                    .buttonStyle(.borderedProminent)
            }.padding(.top, 12)
        }
        .padding(28).frame(maxWidth: 1060, alignment: .leading).frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.wall)
        .onAppear { if ticked.isEmpty { ticked = Dictionary(uniqueKeysWithValues: plan.decisions.filter(\.startsTicked).map { ($0.id, $0.status) }) } }
    }
}

/// One decision read from the game files, with its words and the pictures it names.
struct DecisionRow: View {
    let plan: ImportPlan
    let decision: DecisionPlan
    @Binding var ticked: [String: Status]
    @State private var expanded = false

    var body: some View {
        let urls = decision.picks.prefix(4).compactMap { fp in plan.iterations.lazy.flatMap(\.pictures).first { $0.fingerprint == fp }?.urls.first }
        HStack(alignment: .top, spacing: 12) {
            Toggle("Import \(decision.title)", isOn: Binding(get: { ticked[decision.id] != nil }, set: { ticked[decision.id] = $0 ? decision.status : nil }))
                .toggleStyle(.checkbox).labelsHidden().padding(.top, 2)
            VStack(alignment: .leading, spacing: 5) {
                Text(decision.title).font(Theme.label)
                Text([shortDay(decision.date), decision.topic, "\(decision.sourceFile), line \(decision.sourceLine)"].compactMap { $0 }.joined(separator: " · "))
                    .font(Theme.fact).foregroundStyle(.secondary)
                Text(decision.readableText).font(.system(size: 12)).foregroundStyle(.secondary)
                    .lineLimit(expanded ? nil : 2).textSelection(.enabled)
                    .onTapGesture { expanded.toggle() }.help(expanded ? "Show less" : "Show all the words")
                if let doubt = decision.doubt {
                    Label("Check this: \(doubt).", systemImage: "exclamationmark.circle").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.accentText)
                }
                if !urls.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(urls, id: \.self) { FilePicture(url: $0, side: 220).frame(width: 88, height: 50).clipShape(RoundedRectangle(cornerRadius: 5)) }
                        if decision.picks.count > 4 { Text("+\(decision.picks.count - 4)").font(Theme.fact).foregroundStyle(.secondary) }
                    }
                }
            }
            Spacer(minLength: 8)
            Picker("Status", selection: Binding(get: { ticked[decision.id] ?? decision.status }, set: { ticked[decision.id] = $0 })) {
                Text("Locked").tag(Status.locked); Text("Chosen").tag(Status.chosen)
            }.labelsHidden().fixedSize()
        }.padding(.vertical, 12)
    }
}

/// Decisions that appeared in the game files since you last looked, grouped with likely duplicates together.
/// Nothing is recorded until you confirm a group or the whole review.
struct DecisionReviewSheet: View {
    @Environment(AppModel.self) private var model
    let plan: ImportPlan
    /// Going through old files: nothing starts ticked, since you may have passed these over on purpose.
    var old = false
    @State private var ticked: [String: Status] = [:]
    @State private var filter = 0
    @State private var initialized = false

    private var allGroups: [DecisionGroup] { DecisionGrouping.group(plan.decisions) }
    private var dupGroupCount: Int { allGroups.filter(\.isLikelyDuplicate).count }
    private var clearCount: Int { plan.decisions.filter(\.isClear).count }
    private var doubtCount: Int { plan.decisions.filter { !$0.isClear }.count }

    private var visibleGroups: [DecisionGroup] {
        switch filter {
        case 1: return allGroups.filter(\.isLikelyDuplicate)
        case 2: return DecisionGrouping.group(plan.decisions.filter(\.isClear))
        case 3: return DecisionGrouping.group(plan.decisions.filter { !$0.isClear })
        default: return allGroups
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(old ? "Decisions in your game files that aren't on the board" : "New decisions in your game files")
                .font(.system(size: 20, weight: .bold))
            Text(old ? "Tick the ones that still hold. Confirm one group at a time, or confirm all at the bottom."
                     : "Likely duplicates are grouped together. Confirm one group at a time without dismissing the rest.")
                .font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 4)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    filterPicker
                    Spacer(minLength: 8)
                    bulkButtons
                }
                VStack(alignment: .leading, spacing: 8) {
                    filterPicker
                    bulkButtons
                }
            }
            .padding(.top, 12).padding(.bottom, 10)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(visibleGroups) { group in
                        DecisionGroupCard(
                            plan: plan,
                            group: group,
                            ticked: $ticked,
                            onConfirmGroup: { confirm(group) }
                        )
                    }
                    if visibleGroups.isEmpty {
                        Text("Nothing in this filter.").font(.system(size: 12.5)).foregroundStyle(.secondary).padding(.top, 32)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .padding(.vertical, 2)
            }

            Divider().padding(.top, 8)
            HStack {
                Text("\(plan.decisions.count) waiting · \(ticked.count) ticked")
                    .font(Theme.fact).foregroundStyle(.secondary)
                Spacer()
                Button(old ? "Cancel" : "Later", role: .cancel) { model.reviewingDecisions = false; model.oldDecisions = nil }.keyboardShortcut(.cancelAction)
                Button(ticked.isEmpty ? "Dismiss All" : "Add \(ticked.count) Decision\(ticked.count == 1 ? "" : "s")") { model.decide(plan, ticked: ticked) }
                    .buttonStyle(.borderedProminent)
            }.padding(.top, 12)
        }
        .padding(22)
        .frame(minWidth: 560, idealWidth: 820, maxWidth: 880, minHeight: 420, idealHeight: 600, maxHeight: 700)
        .onAppear {
            if !initialized {
                ticked = old ? [:] : Dictionary(uniqueKeysWithValues: plan.decisions.filter(\.startsTicked).map { ($0.id, $0.status) })
                initialized = true
            }
        }
    }

    private var filterPicker: some View {
        Picker("Filter", selection: $filter) {
            Text("All · \(plan.decisions.count)").tag(0)
            Text("Duplicates · \(dupGroupCount)").tag(1)
            Text("Clear · \(clearCount)").tag(2)
            Text("Check · \(doubtCount)").tag(3)
        }
        .pickerStyle(.segmented).labelsHidden().fixedSize()
    }

    private var bulkButtons: some View {
        HStack(spacing: 8) {
            Button("Tick Shown") {
                for d in visibleGroups.flatMap(\.decisions) where ticked[d.id] == nil { ticked[d.id] = d.status }
            }
            Button("Untick All") { ticked = [:] }
        }
        .controlSize(.small)
    }

    private func confirm(_ group: DecisionGroup) {
        let groupIDs = Set(group.decisions.map(\.id))
        model.decideGroup(group, in: plan, ticked: ticked, old: old)
        for id in groupIDs { ticked[id] = nil }
    }
}

private struct DecisionGroupCard: View {
    let plan: ImportPlan
    let group: DecisionGroup
    @Binding var ticked: [String: Status]
    let onConfirmGroup: () -> Void

    private var tickedCount: Int { group.decisions.filter { ticked[$0.id] != nil }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    heading
                    Spacer(minLength: 8)
                    controls
                }
                VStack(alignment: .leading, spacing: 8) {
                    heading
                    controls
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background((group.isLikelyDuplicate ? Theme.accent : Color.primary).opacity(group.isLikelyDuplicate ? 0.10 : 0.04))

            Divider()
            VStack(spacing: 0) {
                ForEach(Array(group.decisions.enumerated()), id: \.element.id) { index, d in
                    DecisionRow(plan: plan, decision: d, ticked: $ticked)
                        .padding(.horizontal, 14)
                    if index < group.decisions.count - 1 { Divider().padding(.horizontal, 14) }
                }
            }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder((group.isLikelyDuplicate ? Theme.accent : Color.primary).opacity(group.isLikelyDuplicate ? 0.35 : 0.10), lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var heading: some View {
        HStack(spacing: 8) {
            Image(systemName: group.isLikelyDuplicate ? "square.on.square" : "folder")
                .foregroundStyle(group.isLikelyDuplicate ? Theme.accentText : Color.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(group.label).font(.system(size: 13.5, weight: .semibold)).lineLimit(2)
                HStack(spacing: 6) {
                    if let reason = group.reason {
                        Text("Likely duplicate · \(reason)")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.accentText)
                    }
                    Text("\(group.decisions.count) item\(group.decisions.count == 1 ? "" : "s")")
                        .font(Theme.fact).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 6) {
            if group.isLikelyDuplicate, let best = group.decisions.first {
                Button("Keep Best") {
                    for d in group.decisions { ticked[d.id] = nil }
                    ticked[best.id] = best.status
                }
            }
            Button("All") { for d in group.decisions where ticked[d.id] == nil { ticked[d.id] = d.status } }
            Button("None") { for d in group.decisions { ticked[d.id] = nil } }
            Button(tickedCount == 0 ? "Skip Group" : "Confirm \(tickedCount)") { onConfirmGroup() }
                .buttonStyle(.borderedProminent)
        }
        .controlSize(.small)
    }
}
