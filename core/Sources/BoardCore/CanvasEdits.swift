import CoreGraphics
import Foundation

/// A named box around cards.
public struct FrameState: Equatable, Sendable {
    public var title: String
    public var x: Double, y: Double, width: Double, height: Double
    /// Visual style: nil/"box" shows a subtle outline box; "cluster" renders a floating editorial heading + palette strip.
    public var style: String?
    /// Optional hex swatches ("#RRGGBB") displayed alongside a cluster header.
    public var palette: [String]

    public init(title: String, x: Double, y: Double, width: Double, height: Double, style: String? = nil, palette: [String] = []) {
        self.title = title; self.x = x; self.y = y; self.width = width; self.height = height
        self.style = style; self.palette = palette
    }
    public init?(_ record: Record) {
        guard let x = record["x"]?.numberValue, let y = record["y"]?.numberValue,
              let width = record["width"]?.numberValue, let height = record["height"]?.numberValue else { return nil }
        let style = record["style"]?.stringValue
        let palette = record["palette"]?.arrayValue?.compactMap(\.stringValue) ?? []
        self.init(title: record.title, x: x, y: y, width: width, height: height, style: style, palette: palette)
    }
    public var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
    public var isCluster: Bool { style == "cluster" }

    public static let titleBand = 40.0, clusterHeader = 66.0, padding = 20.0, smallest = CGSize(width: 160, height: 100)
    public static func around(_ cards: [CGRect], title: String, style: String? = nil, palette: [String] = []) -> FrameState? {
        guard let first = cards.first else { return nil }
        let all = cards.dropFirst().reduce(first) { $0.union($1) }
        let topBand = style == "cluster" ? clusterHeader : titleBand
        return FrameState(title: title, x: all.minX - padding, y: all.minY - topBand - padding,
                          width: all.width + padding * 2, height: all.height + topBand + padding * 2,
                          style: style, palette: palette)
    }
    /// A card belongs to a frame when its middle is inside it; it then moves with the frame.
    public func holds(_ card: CGRect) -> Bool { rect.contains(CGPoint(x: card.midX, y: card.midY)) }
}

/// A line between two things, with a few words on it.
public struct LinkState: Equatable, Sendable {
    public var from: String, to: String, label: String
    public init(from: String, to: String, label: String) { self.from = from; self.to = to; self.label = label }
    public init?(_ record: Record) {
        guard let from = record["from"]?.stringValue, let to = record["to"]?.stringValue else { return nil }
        self.init(from: from, to: to, label: record["label"]?.stringValue ?? "")
    }
}

/// How a connection is drawn between two cards: from the side of one that faces the other.
public struct LinkRoute: Equatable, Sendable {
    public var start: CGPoint, control1: CGPoint, control2: CGPoint, end: CGPoint

    public init(from a: CGRect, to b: CGRect) {
        let dx = b.midX - a.midX, dy = b.midY - a.midY
        // Sideways when the cards are further apart across than down, measured against their shape.
        if abs(dx) * a.height > abs(dy) * a.width {
            self.init(start: CGPoint(x: dx > 0 ? a.maxX : a.minX, y: a.midY), end: CGPoint(x: dx > 0 ? b.minX : b.maxX, y: b.midY), sideways: true)
        } else {
            self.init(start: CGPoint(x: a.midX, y: dy > 0 ? a.maxY : a.minY), end: CGPoint(x: b.midX, y: dy > 0 ? b.minY : b.maxY), sideways: false)
        }
    }
    public init(start: CGPoint, end: CGPoint, sideways: Bool) {
        self.start = start; self.end = end
        let half = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
        control1 = sideways ? CGPoint(x: half.x, y: start.y) : CGPoint(x: start.x, y: half.y)
        control2 = sideways ? CGPoint(x: half.x, y: end.y) : CGPoint(x: end.x, y: half.y)
    }
    /// Halfway along the curve, where the label sits.
    public var middle: CGPoint {
        CGPoint(x: (start.x + 3 * control1.x + 3 * control2.x + end.x) / 8, y: (start.y + 3 * control1.y + 3 * control2.y + end.y) / 8)
    }
}

extension CardState {
    public static let noteHeight = 104.0

    /// Lines cards up in a block at their top left corner, keeping the order you'd read them in.
    public static func tidied(_ cards: [(id: String, frame: CGRect)]) -> [String: CGPoint] {
        guard !cards.isEmpty else { return [:] }
        let gap = 28.0
        let columns = Int(Double(cards.count).squareRoot().rounded(.up))
        let origin = CGPoint(x: cards.map(\.frame.minX).min()!, y: cards.map(\.frame.minY).min()!)
        // Cards whose tops are close count as one row, read left to right.
        let rows = cards.sorted { ($0.frame.minY, $0.frame.minX) < ($1.frame.minY, $1.frame.minX) }
            .reduce(into: [[(id: String, frame: CGRect)]]()) { rows, card in
                if let top = rows.last?.first?.frame.minY, card.frame.minY - top < 90 { rows[rows.count - 1].append(card) } else { rows.append([card]) }
            }
        let ordered = rows.flatMap { $0.sorted { ($0.frame.minX, $0.id) < ($1.frame.minX, $1.id) } }
        let width = ordered.map(\.frame.width).max()!
        var spots: [String: CGPoint] = [:]
        var y = origin.y
        for start in stride(from: 0, to: ordered.count, by: columns) {
            let row = ordered[start..<min(start + columns, ordered.count)]
            for (i, card) in row.enumerated() { spots[card.id] = CGPoint(x: origin.x + Double(i) * (width + gap), y: y) }
            y += row.map(\.frame.height).max()! + gap
        }
        return spots
    }
}

/// One change you can make on a canvas. Each says how the thing looked before, so it can be undone
/// and so it is refused if somebody else changed the thing in the meantime. `nil` means "not there".
public enum CanvasEdit: Equatable, Sendable {
    case card(String, from: CardState?, to: CardState?)
    case frame(String, from: FrameState?, to: FrameState?)
    case link(String, from: LinkState?, to: LinkState?)
    /// A note's text.
    case note(String, from: String?, to: String?)

    public var reversed: CanvasEdit {
        switch self {
        case .card(let id, let a, let b): .card(id, from: b, to: a)
        case .frame(let id, let a, let b): .frame(id, from: b, to: a)
        case .link(let id, let a, let b): .link(id, from: b, to: a)
        case .note(let id, let a, let b): .note(id, from: b, to: a)
        }
    }
    public var changesSomething: Bool {
        switch self {
        case .card(_, let a, let b): a != b
        case .frame(_, let a, let b): a != b
        case .link(_, let a, let b): a != b
        case .note(_, let a, let b): a != b
        }
    }

    public static func noteTitle(_ text: String) -> String {
        let first = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        return String(first.trimmingCharacters(in: .whitespaces).prefix(60))
    }
}

extension Workspace {
    public func frames(on board: String) -> [Record] {
        records(under: "boards/\(board)/frames").compactMap { try? readIfPresent($0) }.filter { !$0.isArchived }.sorted { $0.id < $1.id }
    }

    public func links() -> [Record] {
        records(under: "links").compactMap { try? readIfPresent($0) }.filter { !$0.isArchived }.sorted { $0.id < $1.id }
    }

    public func perform(_ edit: CanvasEdit, on board: String, by actor: Actor) throws {
        switch edit {
        case .card(let item, let from, let to):
            try setCard(item, on: board, from: from, to: to, by: actor)
        case .frame(let id, let from, let to):
            _ = try read(.board(board))
            try set(.frame(board: board, id: id), from: from, to: to, read: FrameState.init, by: actor, name: "frame") { s in
                var f: Fields = ["title": .string(s.title), "x": .double(s.x), "y": .double(s.y), "width": .double(s.width), "height": .double(s.height)]
                f["style"] = s.style.map(JSONValue.string) ?? .null
                f["palette"] = s.palette.isEmpty ? .null : .array(s.palette.map(JSONValue.string))
                return f
            }
        case .link(let id, let from, let to):
            if from == nil, let to {
                for end in [to.from, to.to] where try item(end).isArchived { throw CoreError.invalid("\(end) is archived") }
                guard to.from != to.to else { throw CoreError.invalid("a thing can't be linked to itself") }
            }
            try set(.link(id), from: from, to: to, read: LinkState.init, by: actor, name: "connection") { s in
                ["from": .string(s.from), "to": .string(s.to), "label": .string(s.label)]
            }
        case .note(let id, let from, let to):
            try setNote(id, from: from, to: to, by: actor)
        }
    }

    /// Takes a frame or connection from `expected` to `target`, if it is still as the caller last saw it.
    private func set<State: Equatable>(_ ref: Ref, from expected: State?, to target: State?, read state: (Record) -> State?,
                                       by actor: Actor, name: String, _ fields: (State) -> Fields) throws {
        try ref.checkIDs()
        let record = try readIfPresent(ref)
        guard record.flatMap({ $0.isArchived ? nil : state($0) }) == expected else { throw CoreError.notAllowed("that \(name) was changed by someone else; look again") }
        guard expected != target else { return }
        let action = expected == nil ? "new \(name)" : target == nil ? "remove \(name)" : "change \(name)"
        try write(ref, expect: expected == nil ? .newOrArchived : .rev(record!.rev), action: action, by: actor) { old in
            var f = old?.fields ?? [:]
            if let target {
                for (k, v) in fields(target) { f[k] = v == .null ? nil : v }
                f["archived"] = nil
            } else { f["archived"] = true }
            return f
        }
    }

    private func setNote(_ id: String, from expected: String?, to target: String?, by actor: Actor) throws {
        try Ref.item(id).checkIDs()
        let record = try readIfPresent(.item(id))
        if let record, record.type != .note { throw CoreError.notAllowed("\(id) isn't a note") }
        guard record.flatMap({ $0.isArchived ? nil : $0["text"]?.stringValue ?? "" }) == expected else {
            throw CoreError.notAllowed("that note was changed by someone else; look again")
        }
        guard expected != target else { return }
        guard let target else {
            try archive(id, rev: record!.rev, by: actor)
            return
        }
        var fields: Fields = ["title": .string(CanvasEdit.noteTitle(target)), "text": .string(target)]
        guard let record else {
            try addItem(.note, title: CanvasEdit.noteTitle(target), id: id, fields: ["text": .string(target)], by: actor)
            return
        }
        if record.isArchived { fields["archived"] = .null }
        try update(id, rev: record.rev, set: fields, by: actor, action: record.isArchived ? "restore note" : "edit note")
    }
}
