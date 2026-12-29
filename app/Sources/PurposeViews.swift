import BoardCore
import SwiftUI

/// Finding a picture by what it's for: walk down job → part → approach → pictures.
struct PurposeScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.purposes.approaches.isEmpty {
            ContentUnavailableView {
                Label("Nothing sorted by purpose yet", systemImage: "list.bullet.indent")
            } description: {
                Text("A session can suggest where each picture belongs with `canvas purpose`. You then correct and confirm it here.")
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    PurposeTreeRows()
                    PurposePictures()
                }
                .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 30)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private enum PurposeKey: Hashable { case job(String), part(String), approach(String) }

private struct ChipBounds: PreferenceKey {
    static let defaultValue: [PurposeKey: Anchor<CGRect>] = [:]
    static func reduce(value: inout [PurposeKey: Anchor<CGRect>], nextValue: () -> [PurposeKey: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

private struct PurposeTreeRows: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let path = model.purposePath
        let tree = model.purposes
        let unsorted = tree.unsorted(topic: model.topic).count
        let lit = !model.purposeShowsUnsorted
        VStack(alignment: .leading, spacing: 26) {
            level(1, "What it does for the player") {
                ForEach(path.jobs, id: \.self) { job in
                    Chip(title: job, count: tree.count(job: job, part: model.topic), on: lit && job == path.job, key: .job(job)) { model.pickJob(job) }
                        .contextMenu { Button("Rename Job…") { model.purposeNaming = PurposeNaming(kind: .job(job), current: job) } }
                }
                if unsorted > 0 || model.purposeShowsUnsorted {
                    Chip(title: "Not sorted yet", count: unsorted, on: model.purposeShowsUnsorted, key: nil) { model.purposeShowsUnsorted = true }
                }
            }
            level(2, "Part of the game") {
                ForEach(path.parts, id: \.self) { part in
                    Chip(title: part, count: tree.count(job: path.job ?? "", part: part), on: lit && part == path.part, key: .part(part)) { model.pickPart(part) }
                }
            }
            level(3, "Approach") {
                ForEach(path.approaches, id: \.id) { approach in
                    ApproachChip(approach: approach, on: lit && approach.id == path.approach?.id)
                }
                if let job = path.job, let part = path.part {
                    Button { model.purposeNaming = PurposeNaming(kind: .newApproach(job: job, part: part), current: "") } label: {
                        Label("New", systemImage: "plus").font(.system(size: 12))
                    }.buttonStyle(.borderless).padding(.vertical, 7).help("A new approach under \(job) → \(part)")
                }
            }
        }
        // Lines from each lit chip to the row below, the chosen way in colour.
        .backgroundPreferenceValue(ChipBounds.self) { bounds in
            GeometryReader { geometry in
                if lit {
                    wires(bounds, geometry, from: path.job.map(PurposeKey.job), to: path.parts.map(PurposeKey.part), chosen: path.part.map(PurposeKey.part))
                    wires(bounds, geometry, from: path.part.map(PurposeKey.part), to: path.approaches.map { .approach($0.id) }, chosen: path.approach.map { .approach($0.id) })
                }
            }.allowsHitTesting(false)
        }
    }

    private func wires(_ bounds: [PurposeKey: Anchor<CGRect>], _ geometry: GeometryProxy, from: PurposeKey?, to: [PurposeKey], chosen: PurposeKey?) -> some View {
        ZStack {
            if let from, let a = bounds[from] {
                let start = geometry[a]
                // The chosen line is drawn last, so it lies on top.
                ForEach(to.sorted { ($0 == chosen ? 1 : 0) < ($1 == chosen ? 1 : 0) }, id: \.self) { key in
                    if let b = bounds[key] {
                        let end = geometry[b]
                        Path { p in
                            let (s, e) = (CGPoint(x: start.midX, y: start.maxY), CGPoint(x: end.midX, y: end.minY))
                            p.move(to: s)
                            p.addCurve(to: e, control1: CGPoint(x: s.x, y: (s.y + e.y) / 2), control2: CGPoint(x: e.x, y: (s.y + e.y) / 2))
                        }
                        .stroke(key == chosen ? Theme.accent : Color.primary.opacity(0.14), lineWidth: key == chosen ? 2.2 : 1)
                    }
                }
            }
        }
    }

    private func level<Content: View>(_ number: Int, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(number)  \(title.uppercased())").font(.system(size: 10.5, weight: .semibold)).kerning(0.7).foregroundStyle(.tertiary)
            Flow { content() }.frame(maxWidth: .infinity)
        }
    }
}

private struct Chip: View {
    let title: String
    let count: Int
    let on: Bool
    let key: PurposeKey?
    var confirmed = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if confirmed { Image(systemName: "checkmark.circle.fill").font(.system(size: 10)) }
                Text(title).font(.system(size: 13, weight: on ? .semibold : .regular))
                Text("\(count)").font(.system(size: 11).monospacedDigit()).foregroundStyle(on ? Theme.accentText.opacity(0.85) : .secondary)
            }
            .foregroundStyle(on ? AnyShapeStyle(Theme.accentText) : AnyShapeStyle(.secondary))
            .padding(.horizontal, 13).padding(.vertical, 7)
            // Solid underneath, so the lines pass behind.
            .background { Capsule().fill(Theme.wall); Capsule().fill(on ? Theme.accent.opacity(0.13) : Theme.card.opacity(0.7)) }
            .overlay { Capsule().strokeBorder(on ? Theme.accent : Color.primary.opacity(0.13), lineWidth: on ? 1.5 : 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .anchorPreference(key: ChipBounds.self, value: .bounds) { bounds in key.map { [$0: bounds] } ?? [:] }
        .accessibilityLabel("\(title), \(count) pictures\(confirmed ? ", confirmed" : "")")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// An approach takes pictures dragged onto it.
private struct ApproachChip: View {
    @Environment(AppModel.self) private var model
    let approach: Record
    let on: Bool
    @State private var targeted = false

    var body: some View {
        Chip(title: approach.title, count: model.purposes.pictures(of: approach).count, on: on || targeted, key: .approach(approach.id),
             confirmed: approach.status == .chosen) { model.pickApproach(approach) }
            .dropDestination(for: String.self) { ids, _ in
                guard let art = ids.first.flatMap({ model.library.all[$0] }), art.type == .art else { return false }
                let from = model.purposeShowsUnsorted ? nil : model.purposePath.approach?.id
                guard from != approach.id else { return false }
                model.putPicture(art, in: approach.id, from: from)
                return true
            } isTargeted: { targeted = $0 }
            .contextMenu { ApproachItems(approach: approach) }
    }
}

private struct ApproachItems: View {
    @Environment(AppModel.self) private var model
    let approach: Record

    var body: some View {
        if approach.status == .chosen { Button("Unconfirm") { model.confirm(approach, false) } }
        else { Button("Confirm") { model.confirm(approach) } }
        Button("Rename…") { model.purposeNaming = PurposeNaming(kind: .approach(approach.id), current: approach.title) }
        Menu("Move to Job") {
            ForEach(model.purposes.jobs.filter { $0 != PurposeTree.job(approach) }, id: \.self) { job in
                Button(job) { model.move(approach, toJob: job) }
            }
        }
        Divider()
        Button("Put Away") { model.putAway(approach) }
    }
}

/// The bottom row: the pictures at the end of the lit path.
private struct PurposePictures: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let path = model.purposePath
        let unsorted = model.purposeShowsUnsorted
        let groups = unsorted ? model.purposes.unsorted(topic: model.topic) : path.approach.map(model.purposes.pictures(of:)) ?? []
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 10) {
                    approachHeading(groupsCount: groups.count, path: path, unsorted: unsorted)
                    Spacer()
                    approachActions(path: path, unsorted: unsorted)
                }
                VStack(alignment: .leading, spacing: 8) {
                    approachHeading(groupsCount: groups.count, path: path, unsorted: unsorted)
                    HStack(spacing: 10) { approachActions(path: path, unsorted: unsorted) }
                }
            }
            if groups.isEmpty {
                Text(unsorted ? "Everything has a place." : "No pictures here yet. Drag some onto this approach from another one.")
                    .font(.system(size: 12.5)).foregroundStyle(.secondary).padding(.vertical, 20)
            } else {
                LazyVGrid(columns: cardColumns, alignment: .leading, spacing: 24) {
                    ForEach(groups) { g in Card(record: g.main, versions: g.versions.count).id(g.main.id).draggable(g.main.id) }
                }
            }
        }
        .onChange(of: groups.map(\.id), initial: true) { _, ids in model.show(ids) }
    }

    private func approachHeading(groupsCount: Int, path: PurposePath, unsorted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(unsorted ? "Not sorted yet" : path.approach?.title ?? "").font(Theme.section)
            Text(unsorted ? "Pictures no approach has. Drag one onto an approach after picking a job, or right-click it."
                 : "\(path.job ?? "") → \(path.part ?? "") · \(groupsCount) picture\(groupsCount == 1 ? "" : "s")")
                .font(.system(size: 12)).foregroundStyle(.tertiary)
        }
    }

    @ViewBuilder private func approachActions(path: PurposePath, unsorted: Bool) -> some View {
        if !unsorted, let approach = path.approach {
            if approach.status == .chosen {
                Label("Confirmed by you", systemImage: "checkmark.circle.fill").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.accentText)
            } else {
                Text("Suggested by an agent").font(.system(size: 12)).foregroundStyle(.secondary)
                Button("Confirm") { model.confirm(approach) }.help("This is right. Sessions then need your words to change it.")
            }
            Menu { ApproachItems(approach: approach) } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }
    }
}

/// Right-click a picture: where else it should be.
struct PurposeMoveItems: View {
    @Environment(AppModel.self) private var model
    let art: Record

    var body: some View {
        let here = model.kind == .purpose && !model.purposeShowsUnsorted ? model.purposePath.approach : nil
        let holding = Set(model.purposes.paths(containing: art).map(\.id))
        Menu(holding.isEmpty ? "Put In" : "Move To") { tree(skipping: here.map { [$0.id] } ?? []) { model.putPicture(art, in: $0.id, from: here?.id) } }
        if !holding.isEmpty { Menu("Also Put In") { tree(skipping: holding) { model.putPicture(art, in: $0.id, keep: true) } } }
        if let here, holding.contains(here.id) { Button("Take Out of “\(here.title)”") { model.takeOut(art, of: here.id) } }
    }

    private func tree(skipping: Set<String>, pick: @escaping (Record) -> Void) -> some View {
        ForEach(model.purposes.jobs, id: \.self) { job in
            Menu(job) {
                ForEach(model.purposes.parts(of: job), id: \.self) { part in
                    Section(part) {
                        ForEach(model.purposes.approaches(job: job, part: part).filter { !skipping.contains($0.id) }, id: \.id) { approach in
                            Button(approach.title) { pick(approach) }
                        }
                    }
                }
            }
        }
    }
}

/// The one-line box for naming an approach or a job.
struct PurposeNameSheet: View {
    @Environment(AppModel.self) private var model
    let naming: PurposeNaming
    @State private var text = ""
    @FocusState private var focused: Bool

    private var heading: String {
        switch naming.kind {
        case .newApproach(let job, let part): "New approach under \(job) → \(part)"
        case .approach: "Rename this approach"
        case .job: "Rename this job"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(heading).font(.system(size: 14, weight: .bold))
            TextField("Name", text: $text).textFieldStyle(.roundedBorder).focused($focused).onSubmit { model.finishNaming(naming, text) }
            HStack {
                Spacer()
                Button("Cancel") { model.purposeNaming = nil }.keyboardShortcut(.cancelAction)
                Button("Save") { model.finishNaming(naming, text) }.keyboardShortcut(.defaultAction)
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20).frame(width: 360)
        .onAppear { text = naming.current; focused = true }
    }
}

/// Lays things out in centred rows, starting a new row when one is full.
private struct Flow: Layout {
    var spacing: CGFloat = 10

    private func rows(_ subviews: Subviews, width: CGFloat) -> [(indices: [Int], width: CGFloat, height: CGFloat)] {
        var out: [(indices: [Int], width: CGFloat, height: CGFloat)] = []
        for (i, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            if let last = out.last, last.width + spacing + size.width <= width {
                out[out.count - 1] = (last.indices + [i], last.width + spacing + size.width, max(last.height, size.height))
            } else {
                out.append(([i], size.width, size.height))
            }
        }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 600
        let all = rows(subviews, width: width)
        return CGSize(width: width, height: all.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(all.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            var x = bounds.minX + max((bounds.width - row.width) / 2, 0)
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }
}
