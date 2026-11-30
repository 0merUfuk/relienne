import CoreGraphics
import Foundation

/// Where one card sits on a canvas, in canvas points.
public struct CardState: Equatable, Sendable {
    public var x: Double, y: Double, width: Double
    public init(x: Double, y: Double, width: Double) { self.x = x; self.y = y; self.width = width }
    public init?(_ placement: Record) {
        guard let x = placement["x"]?.numberValue, let y = placement["y"]?.numberValue, let width = placement["width"]?.numberValue else { return nil }
        self.init(x: x, y: y, width: width)
    }

    public static let defaultWidth = 240.0
    static let inset = 8.0, caption = 48.0
    /// A card is a 16:9 picture in a thin border with two lines under it.
    public static func height(width: Double) -> Double { (width - inset * 2) * 9 / 16 + inset + caption }
    public var frame: CGRect { CGRect(x: x, y: y, width: width, height: Self.height(width: width)) }

    /// The closest free place to `point` for one more card, searching outwards in a grid.
    public static func freeSpot(near point: CGPoint, width: Double, avoiding taken: [CGRect]) -> CGPoint {
        let gap = 28.0, stepX = width + gap, stepY = height(width: width) + gap
        for ring in 0...40 {
            var candidates: [CGPoint] = []
            for row in -ring...ring {
                for column in -ring...ring where max(abs(row), abs(column)) == ring {
                    candidates.append(CGPoint(x: point.x + Double(column) * stepX, y: point.y + Double(row) * stepY))
                }
            }
            // Nearest first; on a tie, to the right and then below, the way people read.
            candidates.sort { a, b in
                let da = hypot(a.x - point.x, a.y - point.y), db = hypot(b.x - point.x, b.y - point.y)
                return da != db ? da < db : (a.y, -a.x) > (b.y, -b.x)
            }
            if let free = candidates.first(where: { c in
                let r = CGRect(x: c.x, y: c.y, width: width, height: height(width: width)).insetBy(dx: -gap / 2, dy: -gap / 2)
                return !taken.contains { $0.intersects(r) }
            }) { return free }
        }
        return CGPoint(x: point.x, y: (taken.map(\.maxY).max() ?? point.y) + gap)
    }
}

/// What part of a canvas the window shows: screen = canvas × zoom + offset.
public struct CanvasView: Equatable, Sendable {
    public static let minZoom = 0.15, maxZoom = 2.0
    public var zoom: Double
    public var offset: CGSize
    public init(zoom: Double = 1, offset: CGSize = .zero) { self.zoom = zoom; self.offset = offset }

    public func screen(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * zoom + offset.width, y: p.y * zoom + offset.height) }
    public func screen(_ r: CGRect) -> CGRect { CGRect(origin: screen(r.origin), size: CGSize(width: r.width * zoom, height: r.height * zoom)) }
    public func canvas(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - offset.width) / zoom, y: (p.y - offset.height) / zoom) }

    public func zoomed(to value: Double, around anchor: CGPoint) -> CanvasView {
        let z = min(max(value, Self.minZoom), Self.maxZoom), fixed = canvas(anchor)
        return CanvasView(zoom: z, offset: CGSize(width: anchor.x - fixed.x * z, height: anchor.y - fixed.y * z))
    }
    public func panned(by delta: CGSize) -> CanvasView {
        CanvasView(zoom: zoom, offset: CGSize(width: offset.width + delta.width, height: offset.height + delta.height))
    }

    /// Shows all of `content`, centred, without going past full size.
    public static func fitting(_ content: CGRect, in size: CGSize, padding: Double) -> CanvasView {
        let room = CGSize(width: max(size.width - padding * 2, 1), height: max(size.height - padding * 2, 1))
        let zoom = min(max(min(room.width / max(content.width, 1), room.height / max(content.height, 1)), minZoom), 1)
        return CanvasView(zoom: zoom, offset: CGSize(width: size.width / 2 - content.midX * zoom, height: size.height / 2 - content.midY * zoom))
    }
}

extension Workspace {
    /// Canvases that haven't been put away, oldest first.
    public func boards() -> [Record] {
        records(under: "boards").compactMap { ref -> Record? in
            guard case .board = ref, let r = try? readIfPresent(ref), !r.isArchived else { return nil }
            return r
        }
        .sorted { ($0["created"]?.stringValue ?? "", $0.id) < ($1["created"]?.stringValue ?? "", $1.id) }
    }

    @discardableResult
    public func renameBoard(_ id: String, rev: Int, title: String, by actor: Actor) throws -> Record {
        try write(.board(id), expect: .rev(rev), action: "rename canvas", by: actor) { old in
            var f = old!.fields; f["title"] = .string(title); return f
        }
    }

    /// Hides a canvas. Its cards and everything on them are kept.
    @discardableResult
    public func archiveBoard(_ id: String, rev: Int, by actor: Actor) throws -> Record {
        try write(.board(id), expect: .rev(rev), action: "remove canvas", by: actor) { old in
            var f = old!.fields; f["archived"] = true; return f
        }
    }

    /// Takes one card from `expected` to `target` (`nil` means not on the canvas). Refused if the card is no
    /// longer how the caller last saw it, so undo can never overwrite somebody else's change.
    public func setCard(_ item: String, on board: String, from expected: CardState?, to target: CardState?, by actor: Actor) throws {
        let ref = Ref.placement(board: board, item: item)
        try ref.checkIDs()
        let record = try readIfPresent(ref)
        let current = record.flatMap { $0.isArchived ? nil : CardState($0) }
        guard current == expected else { throw CoreError.notAllowed("that card was changed by someone else; look again") }
        guard current != target else { return }
        switch (current, target) {
        case (nil, let to?): try place(item, on: board, x: to.x, y: to.y, width: to.width, by: actor)
        case (_?, nil): try removeFromBoard(item, on: board, rev: record!.rev, by: actor)
        case (let from?, let to?):
            guard from.width == to.width else { throw CoreError.notAllowed("cards can't be resized yet") }
            try move(item, on: board, rev: record!.rev, x: to.x, y: to.y, by: actor)
        case (nil, nil): break
        }
    }
}
