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
            Text("Game Canvas keeps its own board file. Your game folders are only read.").foregroundStyle(.secondary).padding(.top, 8)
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

/// Decisions that appeared in the game files since you last looked. Nothing is recorded until you say.
struct DecisionReviewSheet: View {
    @Environment(AppModel.self) private var model
    let plan: ImportPlan
    /// Going through old files: nothing starts ticked, since you may have passed these over on purpose.
    var old = false
    @State private var ticked: [String: Status] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(old ? "Decisions in your game files that aren't on the board" : "New decisions in your game files").font(.system(size: 20, weight: .bold))
            Text(old ? "Tick the ones that still hold. A choice from an old log may have been replaced since."
                     : "Ticked: records that name their pictures, and locks. What you leave unticked is not asked again.")
                .font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 4).padding(.bottom, 10)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(plan.decisions.filter(\.isClear) + plan.decisions.filter { !$0.isClear }) { d in
                        DecisionRow(plan: plan, decision: d, ticked: $ticked)
                        Divider()
                    }
                }
            }
            HStack {
                Button("Tick All") { for d in plan.decisions where ticked[d.id] == nil { ticked[d.id] = d.status } }
                Button("Untick All") { ticked = [:] }
                Spacer()
                Button(old ? "Cancel" : "Later", role: .cancel) { model.reviewingDecisions = false; model.oldDecisions = nil }.keyboardShortcut(.cancelAction)
                Button(ticked.isEmpty ? "Add None" : "Add \(ticked.count) Decision\(ticked.count == 1 ? "" : "s")") { model.decide(plan, ticked: ticked) }
                    .buttonStyle(.borderedProminent)
            }.padding(.top, 12)
        }
        .padding(22).frame(width: 780, height: 620)
        .onAppear { ticked = old ? [:] : Dictionary(uniqueKeysWithValues: plan.decisions.filter(\.startsTicked).map { ($0.id, $0.status) }) }
    }
}
