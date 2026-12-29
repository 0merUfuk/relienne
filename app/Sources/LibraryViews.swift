import BoardCore
import SwiftUI

struct LibraryContent: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var model = model
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let id = model.openRound, let round = model.library.all[id] {
                        RoundView(round: round)
                    } else if let id = model.lookAlikeOf, let art = model.library.all[id] {
                        LookAlikeView(art: art)
                    } else {
                        Picker("Arrange", selection: $model.mode) { ForEach(LibraryMode.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                            .pickerStyle(.segmented).labelsHidden().fixedSize()
                        if model.mode == .date { DateView() } else if model.searching { SearchView() } else { TopicView() }
                    }
                }
                .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 30)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .focusable().focused($focused).focusEffectDisabled()
            .onAppear { if !model.searching && !model.editingTextInWindow { focused = true } }
            .onChange(of: model.selection) { _, new in
                if !model.searching && !model.editingTextInWindow { focused = true }
                if let new { withAnimation { proxy.scrollTo(new) } }
            }
            .onChange(of: model.wallFocusRequest) { _, _ in focused = true }
            .onChange(of: model.mode) { _, mode in
                guard let selection = model.selection else { return }
                let target = mode == .date ? model.library.round(of: selection) : selection
                Task { try? await Task.sleep(for: .milliseconds(120)); if let target { proxy.scrollTo(target, anchor: .center) } }
            }
            .onKeyPress(.space) { model.toggleQuickLook(); return .handled }
            .onKeyPress(.leftArrow) { model.step(-1); return .handled }
            .onKeyPress(.rightArrow) { model.step(1); return .handled }
            .onKeyPress(.escape) {
                if model.openRound != nil { model.openRound = nil; return .handled }
                if model.lookAlikeOf != nil { model.lookAlikeOf = nil; return .handled }
                return .ignored
            }
        }
    }
}

let cardColumns = [GridItem(.adaptive(minimum: 236, maximum: 380), spacing: 20, alignment: .top)]
let decisionColumns = [GridItem(.adaptive(minimum: 220, maximum: 360), spacing: 12, alignment: .top)]

struct SectionHeading: View {
    let title: String, detail: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).font(Theme.section)
            Text(detail).font(.system(size: 12).monospacedDigit()).foregroundStyle(.tertiary)
        }
    }
}

struct TopicView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let topics = model.topic.map { [$0] } ?? model.library.topics().map(\.name)
        let sections = topics.map { name in
            (name: name, decided: model.library.decided(topic: name),
             candidates: model.showCandidates ? model.library.candidates(topic: name) : [])
        }.filter { !$0.decided.isEmpty || !$0.candidates.isEmpty }

        // What sessions are waiting on sits above everything; with nothing waiting there is nothing here.
        if model.topic == nil && model.needsCount > 0 { NeedsBanner() }

        if sections.isEmpty {
            ContentUnavailableView {
                Label("Nothing decided here yet", systemImage: "square.dashed")
            } description: {
                Text("Pictures nobody has chosen are hidden.")
            } actions: {
                if !model.showCandidates { Button("Show Candidates") { model.showCandidates = true } }
            }.padding(.top, 60)
        } else {
            LazyVStack(alignment: .leading, spacing: 30) {
                ForEach(sections, id: \.name) { s in
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeading(title: s.name, detail: "\(s.decided.filter { $0.status == .locked }.count) locked · \(s.decided.filter { $0.status == .chosen }.count) chosen")
                        if !s.decided.isEmpty {
                            let textOnly = s.decided.filter { model.library.pictures(of: $0).isEmpty }
                            let withMedia = s.decided.filter { !model.library.pictures(of: $0).isEmpty }
                            if !textOnly.isEmpty {
                                LazyVGrid(columns: decisionColumns, alignment: .leading, spacing: 10) {
                                    ForEach(textOnly, id: \.id) { DecisionChipCard(record: $0).id($0.id) }
                                }
                            }
                            if !withMedia.isEmpty {
                                LazyVGrid(columns: cardColumns, alignment: .leading, spacing: 24) {
                                    ForEach(withMedia, id: \.id) { Card(record: $0).id($0.id) }
                                }
                            }
                        }
                        if !s.candidates.isEmpty {
                            Text("Not chosen · \(s.candidates.count)").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.top, 6)
                            LazyVGrid(columns: cardColumns, alignment: .leading, spacing: 24) {
                                ForEach(s.candidates, id: \.id) { Card(record: $0).id($0.id) }
                            }
                        }
                    }
                }
            }
            .onChange(of: sections.flatMap { $0.decided + $0.candidates }.map(\.id), initial: true) { _, ids in model.show(ids) }
        }
    }
}

struct Card: View {
    @Environment(AppModel.self) private var model
    let record: Record
    var caption: String?
    /// How many versions this one picture stands for.
    var versions = 1
    @State private var hovering = false

    var body: some View {
        let pictures = model.library.pictures(of: record)
        let selected = model.selection == record.id
        VStack(alignment: .leading, spacing: 9) {
            Group {
                if let first = pictures.first {
                    FilePicture(url: model.workspace?.thumbnailURL(of: first))
                } else {
                    // A decision without pictures renders compactly rather than inside an empty 16:9 image frame.
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "text.quote").font(.system(size: 11)).foregroundStyle(.tertiary)
                            Spacer()
                            Pin(status: record.status)
                        }
                        Text(record.title).font(Theme.label).lineLimit(2)
                        if let quote = record["quote"]?.stringValue, quote != record.title {
                            Text("“\(quote)”").font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2)
                        }
                        Text(caption ?? facts).font(Theme.fact).foregroundStyle(.tertiary).lineLimit(1)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.primary.opacity(0.08), lineWidth: 1))
                }
            }
            .modifier(CardAspect(hasMedia: !pictures.isEmpty))
            .overlay {
                if pictures.contains(where: { model.moved.contains($0.id) }) {
                    ZStack { Color.black.opacity(0.45)
                        Label("Original moved · saved preview", systemImage: "exclamationmark.triangle").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white) }
                }
            }
            .overlay(alignment: .bottomLeading) {
                if versions > 1 {
                    Text("+\(versions - 1) version\(versions == 2 ? "" : "s")").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(.black.opacity(0.6), in: Capsule()).padding(8)
                }
            }
            .overlay(alignment: .topLeading) {
                if model.fresh.contains(record.id) {
                    Text("New").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(Theme.accent, in: Capsule()).padding(8)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if hovering && !pictures.isEmpty {
                    Text(pictures.first.map(Media.of) == .model && record.type == .art ? "Space · 3D view"
                         : pictures.first.map(Media.of) == .video && record.type == .art ? "Space · Play" : "Space · Quick Look").font(.system(size: 11, weight: .medium)).foregroundStyle(.white)
                        .padding(.horizontal, 9).padding(.vertical, 4).background(.black.opacity(0.6), in: Capsule()).padding(8)
                }
            }
            .overlay(alignment: .topTrailing) {
                if pictures.count == 1 || record.type == .art, let first = pictures.first { MediaMark(art: first) }
                if pictures.count > 1 && record.type == .decision {
                    Text("\(pictures.count)").font(.system(size: 11, weight: .semibold).monospacedDigit()).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 2).background(.black.opacity(0.55), in: Capsule()).padding(8)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .shadow(color: .black.opacity(hovering ? 0.22 : 0.12), radius: hovering ? 12 : 7, y: hovering ? 6 : 3)
            .overlay { if selected { RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.accent, lineWidth: 3).padding(-4.5) } }

            if !pictures.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(record.title).font(Theme.label).lineLimit(1)
                        Text(caption ?? facts).font(Theme.fact).foregroundStyle(.tertiary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Pin(status: record.status)
                }
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .gesture(TapGesture(count: 2).onEnded { model.focusWall(selecting: record.id); model.toggleQuickLook() })
        .simultaneousGesture(TapGesture().onEnded { model.focusWall(selecting: record.id) })
        .contextMenu {
            Button("Quick Look") { model.selection = record.id; model.toggleQuickLook() }
            Button("Show in Finder") { model.selection = record.id; model.revealSelection() }
            Button("Copy for Chat") { model.selection = record.id; model.copyForChat(record) }
            if let art = pictures.first {
                Divider()
                if model.library.round(of: art.id) != nil { Button("Same Round") { model.selection = record.id; model.showRound(of: art) } }
                Button("Looks Like This") { model.showLookAlikes(of: art) }
            }
            if record.type == .art && model.kind == .purpose && !model.searching { Divider(); PurposeMoveItems(art: record) }
            if AppModel.webLink(record) != nil { Button("Open Decision Page") { model.selection = record.id; model.openPage() } }
            if record.type == .art || record.type == .decision {
                Divider()
                StatusItems(record: record)
            }
        }
        .help(record.title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(record.title), \(record.status?.rawValue ?? "")")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.selection = record.id }
    }

    private var facts: String {
        let it = record["iteration"]?.stringValue ?? model.library.pictures(of: record).first?["iteration"]?.stringValue
        let day = record.type == .art ? nil : shortDay(record["decidedOn"]?.stringValue)
        return [it, day].compactMap { $0 }.joined(separator: " · ")
    }
}

private struct CardAspect: ViewModifier {
    let hasMedia: Bool
    func body(content: Content) -> some View {
        if hasMedia { content.aspectRatio(16.0 / 9.0, contentMode: .fit) } else { content }
    }
}

/// Compact typographic card for text-only decisions in Library so missing images never create blank 16:9 tiles.
struct DecisionChipCard: View {
    @Environment(AppModel.self) private var model
    let record: Record
    @State private var hovering = false

    var body: some View {
        let selected = model.selection == record.id
        let locked = record.status == .locked
        let quote = record["quote"]?.stringValue
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(record.title).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                Spacer(minLength: 4)
                Pin(status: record.status)
            }
            if let quote, !quote.isEmpty, quote != record.title {
                Text("“\(quote)”").font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
            }
            if !facts.isEmpty {
                Text(facts).font(Theme.fact).foregroundStyle(.tertiary).lineLimit(1)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(alignment: .leading) {
            if locked { Theme.accent.frame(width: 3).padding(.vertical, 8) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(selected ? Theme.accent : .primary.opacity(hovering ? 0.18 : 0.08), lineWidth: selected ? 2 : 1)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { model.focusWall(selecting: record.id) }
        .contextMenu {
            Button("Copy for Chat") { model.selection = record.id; model.copyForChat(record) }
            if AppModel.webLink(record) != nil { Button("Open Decision Page") { model.selection = record.id; model.openPage() } }
            if record.type == .decision {
                Divider()
                StatusItems(record: record)
            }
        }
        .help(record.title)
    }

    private var facts: String {
        let it = record["iteration"]?.stringValue
        let day = shortDay(record["decidedOn"]?.stringValue)
        return [it, day].compactMap { $0 }.joined(separator: " · ")
    }
}

struct DateView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let rounds = model.library.rounds(topic: model.topic, search: model.search)
        if rounds.isEmpty {
            ContentUnavailableView("No rounds here", systemImage: "calendar").padding(.top, 60)
        } else {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(rounds, id: \.id) { round in
                    RoundRow(round: round).id(round.id)
                    Divider()
                }
            }
            // By Date keeps the selection as it is: its round is highlighted and its pictures ringed.
            .onChange(of: rounds.map(\.id), initial: true) { _, ids in model.visibleOrder = ids }
        }
    }
}

struct RoundRow: View {
    @Environment(AppModel.self) private var model
    let round: Record

    var body: some View {
        let pictures = model.library.pictures(of: round)
        // Decided pictures come first, so the choice is visible without opening the round.
        let shown = pictures.sorted { rank($0) < rank($1) }
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(round.id).font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                Text([shortDay(round["date"]?.stringValue), "\(pictures.count) pictures"].compactMap { $0 }.joined(separator: "\n")).font(Theme.fact).foregroundStyle(.tertiary)
            }.frame(width: 92, alignment: .leading)
            VStack(alignment: .leading, spacing: 8) {
                Text(round.title).font(.system(size: 15, weight: .bold)).lineLimit(1)
                if let text = round["text"]?.stringValue { Text(text).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2) }
                ViewThatFits(in: .horizontal) {
                    ForEach([6, 5, 4, 3, 2, 1], id: \.self) { n in strip(shown, count: n) }
                }
            }
            Spacer(minLength: 0)
            Button { model.openRound = round.id; model.selection = round.id } label: { Image(systemName: "chevron.right") }
                .buttonStyle(.borderless).help("Open \(round.id)").accessibilityLabel("Open \(round.id)")
        }
        .padding(.vertical, 15)
        .background(model.selection.flatMap(model.library.round(of:)) == round.id ? Color.primary.opacity(0.05) : .clear)
        .contentShape(Rectangle())
        .gesture(TapGesture(count: 2).onEnded { model.openRound = round.id; model.focusWall(selecting: round.id) })
        .simultaneousGesture(TapGesture().onEnded { model.focusWall(selecting: round.id) })
    }

    private func rank(_ r: Record) -> Int { r.status == .locked ? 0 : r.status == .chosen ? 1 : 2 }

    private func strip(_ pictures: [Record], count: Int) -> some View {
        HStack(spacing: 10) {
            ForEach(pictures.prefix(count), id: \.id) { art in
                FilePicture(url: model.workspace?.thumbnailURL(of: art), side: 320)
                    .frame(width: 132, height: 76)
                    .overlay(alignment: .topTrailing) {
                        if art.status == .locked { Circle().fill(Theme.accent).frame(width: 9, height: 9).overlay(Circle().stroke(.white, lineWidth: 1.5)).padding(6) }
                        if art.status == .chosen { Circle().fill(.black.opacity(0.25)).overlay(Circle().strokeBorder(.white, lineWidth: 2)).frame(width: 10, height: 10).padding(6) }
                    }
                    .overlay(alignment: .bottomLeading) { MediaMark(art: art, small: true) }
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay { if model.selection == art.id || model.selected.map({ Library.artIDs($0).contains(art.id) && $0.type == .decision }) == true { RoundedRectangle(cornerRadius: 8).stroke(Theme.accent, lineWidth: 3).padding(-4.5) } }
                    .onTapGesture { model.selection = art.id }
                    .help(art.title)
            }
            if pictures.count > count { Text("+\(pictures.count - count)").font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary) }
        }
        .padding(.vertical, 5)
    }
}

struct RoundView: View {
    @Environment(AppModel.self) private var model
    let round: Record

    var body: some View {
        let pictures = model.library.pictures(of: round).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        VStack(alignment: .leading, spacing: 16) {
            Button { model.openRound = nil } label: { Label(model.searching || model.mode == .topic ? "Back" : "All rounds", systemImage: "chevron.left") }.buttonStyle(.borderless)
            SectionHeading(title: round.title, detail: MediaMark.count(pictures))
            LazyVGrid(columns: cardColumns, alignment: .leading, spacing: 24) {
                ForEach(pictures, id: \.id) { art in
                    Card(record: art, caption: art["files"]?.arrayValue?.first?.objectValue?["name"]?.stringValue).id(art.id)
                }
            }
        }
        .onChange(of: pictures.map(\.id), initial: true) { _, ids in model.show(ids) }
    }
}

/// What typing found: decided things first, then one tile for each other picture.
struct SearchView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let found = model.library.results(topic: model.topic, search: model.search)
        let textures = model.showTextures ? found.textures : []
        if found.isEmpty {
            ContentUnavailableView {
                Label("No matches", systemImage: "magnifyingglass")
            } description: {
                Text(model.topic.map { "Nothing in \($0) has all of those words." } ?? "Nothing has all of those words.")
            } actions: {
                if model.topic != nil { Button("Search Everything") { model.sidebar = .everything } }
            }.padding(.top, 60)
        } else {
            LazyVStack(alignment: .leading, spacing: 30) {
                if !found.decided.isEmpty {
                    let textOnly = found.decided.filter { model.library.pictures(of: $0).isEmpty }
                    let withMedia = found.decided.filter { !model.library.pictures(of: $0).isEmpty }
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeading(title: "Decided", detail: "\(found.decided.count)")
                        if !textOnly.isEmpty {
                            LazyVGrid(columns: decisionColumns, alignment: .leading, spacing: 10) {
                                ForEach(textOnly, id: \.id) { DecisionChipCard(record: $0).id($0.id) }
                            }
                        }
                        if !withMedia.isEmpty {
                            LazyVGrid(columns: cardColumns, alignment: .leading, spacing: 24) {
                                ForEach(withMedia, id: \.id) { r in
                                    Card(record: r, versions: r.type == .art ? model.library.versions(of: r).count : 1).id(r.id)
                                }
                            }
                        }
                    }
                }
                if !found.pictures.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeading(title: "Pictures", detail: "\(found.pictures.count)")
                        PictureGrid(groups: found.pictures)
                    }
                }
                if !found.fromRounds.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeading(title: "From rounds named that way", detail: "\(found.fromRounds.count)")
                        PictureGrid(groups: found.fromRounds)
                    }
                }
                if !found.textures.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 10) {
                            Text("\(found.textures.count) texture file\(found.textures.count == 1 ? "" : "s") \(model.showTextures ? "shown" : "hidden")")
                                .font(.system(size: 12)).foregroundStyle(.secondary)
                            Button(model.showTextures ? "Hide" : "Show") { model.showTextures.toggle() }.controlSize(.small)
                        }
                        if model.showTextures { PictureGrid(groups: textures) }
                    }
                }
            }
            .onChange(of: found.decided.map(\.id) + (found.pictures + found.fromRounds + textures).map(\.id), initial: true) { _, ids in model.show(ids) }
        }
    }
}

/// One card per picture.
struct PictureGrid: View {
    let groups: [PictureGroup]
    var body: some View {
        LazyVGrid(columns: cardColumns, alignment: .leading, spacing: 24) {
            ForEach(groups) { g in Card(record: g.main, versions: g.versions.count).id(g.main.id) }
        }
    }
}

/// Pictures with a similar composition and colouring.
struct LookAlikeView: View {
    @Environment(AppModel.self) private var model
    let art: Record

    var body: some View {
        let _ = model.looksReady
        let near = model.library.lookAlikes(of: art, looks: model.looks)
        VStack(alignment: .leading, spacing: 16) {
            Button { model.lookAlikeOf = nil } label: { Label("Back", systemImage: "chevron.left") }.buttonStyle(.borderless)
            HStack(spacing: 12) {
                FilePicture(url: model.workspace?.thumbnailURL(of: art), side: 320).frame(width: 128, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Looks like “\(art.title)”").font(Theme.section)
                    Text("Judged by colour and layout only, not by what's in the picture.").font(.system(size: 12)).foregroundStyle(.tertiary)
                }
            }
            if model.looks[art.id] == nil {
                ProgressView("Looking through your pictures…").frame(maxWidth: .infinity).padding(.top, 40)
            } else if near.isEmpty {
                ContentUnavailableView("No similar pictures found", systemImage: "photo.on.rectangle").padding(.top, 40)
            } else {
                PictureGrid(groups: near)
            }
        }
        .task(id: art.id) { await model.prepareLooks() }
        .onChange(of: near.map(\.id), initial: true) { _, ids in model.show(ids) }
    }
}
