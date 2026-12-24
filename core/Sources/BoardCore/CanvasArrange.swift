import CoreGraphics
import Foundation

/// A single alignment guide line shown while dragging or resizing a card next to neighbors.
public struct SnapGuide: Equatable, Sendable {
    public enum Axis: Sendable { case vertical, horizontal }
    public let axis: Axis
    /// X coordinate (vertical guide) or Y coordinate (horizontal guide) in canvas points.
    public let position: Double
    /// Span along the orthogonal axis in canvas points.
    public let start: Double, end: Double
}

public enum CanvasAlign: String, CaseIterable, Sendable {
    case left = "Align Left", centerX = "Center Horizontally", right = "Align Right"
    case top = "Align Top", centerY = "Center Vertically", bottom = "Align Bottom"
}

public enum NoteTint: String, CaseIterable, Sendable {
    case warm, amber, sage, slate, coral
    public var label: String { rawValue.capitalized }
}

/// Pure spatial geometry helpers inspired by PureRef packing, Milanote Bento/Columns, and Kosmik smart guides.
public enum CanvasArrange {
    public static let defaultGap = 14.0
    public static let bentoGap = 5.0
    public static let compactNoteWidth = 220.0
    public static let compactDecisionHeight = 82.0

    /// Computes snapped position + visible alignment guide lines relative to sibling rectangles.
    public static func snap(moving: CGRect, to others: [CGRect], threshold: Double = 8, grid: Double? = nil) -> (origin: CGPoint, guides: [SnapGuide]) {
        var x = moving.minX, y = moving.minY
        var xGuide: SnapGuide?
        var yGuide: SnapGuide?

        if let grid, grid > 1 {
            x = (x / grid).rounded() * grid
            y = (y / grid).rounded() * grid
        }

        var bestDX = threshold + 0.001
        let xTargets: [(value: Double, offset: Double)] = [
            (moving.minX, 0),
            (moving.midX, -moving.width / 2),
            (moving.maxX, -moving.width),
        ]
        for other in others {
            let candidates = [other.minX, other.midX, other.maxX]
            for xt in xTargets {
                for cand in candidates {
                    let delta = abs(cand - xt.value)
                    if delta < bestDX {
                        bestDX = delta
                        x = cand + xt.offset
                        xGuide = SnapGuide(axis: .vertical, position: cand, start: min(moving.minY, other.minY) - 12, end: max(moving.maxY, other.maxY) + 12)
                    }
                }
            }
        }

        var bestDY = threshold + 0.001
        let yTargets: [(value: Double, offset: Double)] = [
            (moving.minY, 0),
            (moving.midY, -moving.height / 2),
            (moving.maxY, -moving.height),
        ]
        for other in others {
            let candidates = [other.minY, other.midY, other.maxY]
            for yt in yTargets {
                for cand in candidates {
                    let delta = abs(cand - yt.value)
                    if delta < bestDY {
                        bestDY = delta
                        y = cand + yt.offset
                        yGuide = SnapGuide(axis: .horizontal, position: cand, start: min(moving.minX, other.minX) - 12, end: max(moving.maxX, other.maxX) + 12)
                    }
                }
            }
        }

        return (CGPoint(x: x.rounded(), y: y.rounded()), [xGuide, yGuide].compactMap { $0 })
    }

    /// PureRef-style masonry column packing: keeps natural aspect ratios, removes empty vertical gaps,
    /// and yields crisp equal-width columns inside the target span.
    public static func packMasonry(_ cards: [(id: String, frame: CGRect)], columns: Int? = nil,
                                   gap: Double = defaultGap, origin: CGPoint? = nil,
                                   columnWidth: Double? = nil) -> [String: CGRect] {
        guard !cards.isEmpty else { return [:] }
        let start = origin ?? CGPoint(x: cards.map(\.frame.minX).min()!, y: cards.map(\.frame.minY).min()!)
        let count = max(1, min(cards.count, columns ?? Int(Double(cards.count).squareRoot().rounded(.up))))
        let sorted = cards.sorted { a, b in
            if abs(a.frame.minY - b.frame.minY) > 60 { return a.frame.minY < b.frame.minY }
            return (a.frame.minX, a.id) < (b.frame.minX, b.id)
        }
        let w = columnWidth ?? max(CardState.minWidth, (sorted.map(\.frame.width).reduce(0, +) / Double(sorted.count)).rounded())
        var colHeights = [Double](repeating: start.y, count: count)
        var out: [String: CGRect] = [:]

        for c in sorted {
            // Place each item into the currently shortest column (Pinterest / PureRef waterfall packing).
            let col = colHeights.enumerated().min { $0.element < $1.element }!.offset
            let aspect = c.frame.width > 1 ? c.frame.height / c.frame.width : 9.0 / 16.0
            let h = max(44.0, (w * aspect).rounded())
            let x = (start.x + Double(col) * (w + gap)).rounded()
            let y = colHeights[col].rounded()
            out[c.id] = CGRect(x: x, y: y, width: w.rounded(), height: h)
            colHeights[col] += h + gap
        }
        return out
    }

    /// Shelf-packing without altering individual card sizes (great when you already manually sized hero cards).
    public static func packShelves(_ cards: [(id: String, frame: CGRect)], maxWidth: Double? = nil,
                                   gap: Double = defaultGap, origin: CGPoint? = nil) -> [String: CGPoint] {
        guard !cards.isEmpty else { return [:] }
        let start = origin ?? CGPoint(x: cards.map(\.frame.minX).min()!, y: cards.map(\.frame.minY).min()!)
        let totalArea = cards.reduce(0.0) { $0 + ($1.frame.width + gap) * ($1.frame.height + gap) }
        let widest = Double(cards.map(\.frame.width).max() ?? CGFloat(CardState.defaultWidth))
        let wrapWidth = max(widest, maxWidth ?? (totalArea.squareRoot() * 1.35))

        let ordered = cards.sorted { ($0.frame.height, $0.frame.width, $0.id) > ($1.frame.height, $1.frame.width, $1.id) }
        var out: [String: CGPoint] = [:]
        var x = start.x, y = start.y, rowH = 0.0
        for c in ordered {
            if x > start.x && x - start.x + c.frame.width > wrapWidth {
                x = start.x
                y += rowH + gap
                rowH = 0
            }
            out[c.id] = CGPoint(x: x.rounded(), y: y.rounded())
            x += c.frame.width + gap
            rowH = max(rowH, c.frame.height)
        }
        return out
    }

    public static func align(_ cards: [(id: String, frame: CGRect)], mode: CanvasAlign) -> [String: CGPoint] {
        guard cards.count > 1 else { return [:] }
        let bounds = cards.dropFirst().reduce(cards[0].frame) { $0.union($1.frame) }
        return Dictionary(uniqueKeysWithValues: cards.map { id, f in
            let pt: CGPoint = switch mode {
            case .left: CGPoint(x: bounds.minX.rounded(), y: f.minY)
            case .centerX: CGPoint(x: (bounds.midX - f.width / 2).rounded(), y: f.minY)
            case .right: CGPoint(x: (bounds.maxX - f.width).rounded(), y: f.minY)
            case .top: CGPoint(x: f.minX, y: bounds.minY.rounded())
            case .centerY: CGPoint(x: f.minX, y: (bounds.midY - f.height / 2).rounded())
            case .bottom: CGPoint(x: f.minX, y: (bounds.maxY - f.height).rounded())
            }
            return (id, pt)
        })
    }

    /// Hero-weighted bento composition (Milanote / Dribbble / Cosmos style):
    /// 1 dominant focal Hero piece (~2x supporting scale) anchored beside tightly packed supporting shots,
    /// with any overflow tucked into a balanced justified strip spanning the full cluster width below.
    public static func packHeroBento(_ cards: [(id: String, frame: CGRect, isHero: Bool)],
                                     gap: Double = bentoGap,
                                     origin: CGPoint = .zero,
                                     heroWidth: Double = 440) -> [String: CGRect] {
        guard !cards.isEmpty else { return [:] }
        func aspect(of f: CGRect) -> Double { f.width > 1 && f.height > 1 ? f.width / f.height : (16.0 / 9.0) }
        if cards.count == 1 {
            let c = cards[0]
            let r = aspect(of: c.frame)
            return [c.id: CGRect(x: origin.x.rounded(), y: origin.y.rounded(), width: heroWidth, height: max(80, (heroWidth / r).rounded()))]
        }

        let hero = cards.first(where: \.isHero) ?? cards[0]
        let rest = cards.filter { $0.id != hero.id }
        let heroAspect = aspect(of: hero.frame)
        let clampedHeroW = min(heroWidth, max(320, heroWidth))
        let heroH = max(140, (clampedHeroW / heroAspect).rounded())
        var out: [String: CGRect] = [
            hero.id: CGRect(x: origin.x.rounded(), y: origin.y.rounded(), width: clampedHeroW, height: heroH)
        ]

        // Place up to 2–3 supporting tiles cleanly stacked in a right-hand column matching the Hero's exact height.
        let sideCount = rest.count >= 2 ? min(3, rest.count) : rest.count
        let sideCards = Array(rest.prefix(sideCount))
        let sideX = (origin.x + clampedHeroW + gap).rounded()
        let sideAvailableH = max(80, heroH - gap * Double(max(0, sideCards.count - 1)))
        let sideInvAspectSum = sideCards.reduce(0.0) { $0 + (1.0 / aspect(of: $1.frame)) }
        let sideW = min(280, max(135, (sideAvailableH / max(0.3, sideInvAspectSum)).rounded()))

        var sy = origin.y
        for (i, c) in sideCards.enumerated() {
            let r = aspect(of: c.frame)
            let h = (i == sideCards.count - 1)
                ? max(48, (origin.y + heroH - sy).rounded())
                : max(48, (sideW / r).rounded())
            out[c.id] = CGRect(x: sideX, y: sy.rounded(), width: sideW, height: h)
            sy += h + gap
        }

        // Remaining supporting variations form a flush PureRef-style justified mosaic strip spanning the full hero+side width.
        let overflow = Array(rest.dropFirst(sideCount))
        if !overflow.isEmpty {
            let totalWidth = clampedHeroW + gap + sideW
            let belowY = (max(origin.y + heroH, sy - gap) + gap).rounded()
            let below = packSeamlessMosaic(
                overflow.map { ($0.id, $0.frame) },
                targetWidth: totalWidth,
                gap: gap,
                origin: CGPoint(x: origin.x, y: belowY),
                idealRowHeight: 145
            )
            out.merge(below) { _, b in b }
        }
        return out
    }

    /// PureRef-inspired edge-to-edge justified mosaic packing: scales each row cleanly so every row
    /// fills `targetWidth` flush on both left and right with minimal seam (`gap`) and zero aspect distortion.
    public static func packSeamlessMosaic(_ cards: [(id: String, frame: CGRect)],
                                          targetWidth: Double = 760,
                                          gap: Double = 2,
                                          origin: CGPoint? = nil,
                                          idealRowHeight: Double = 190) -> [String: CGRect] {
        guard !cards.isEmpty else { return [:] }
        let start = origin ?? CGPoint(x: cards.map(\.frame.minX).min()!, y: cards.map(\.frame.minY).min()!)
        func aspect(of f: CGRect) -> Double { f.width > 1 && f.height > 1 ? f.width / f.height : (16.0 / 9.0) }

        var rows: [[(id: String, ratio: Double)]] = []
        var current: [(id: String, ratio: Double)] = []
        var widthAtIdeal = 0.0

        for c in cards {
            let r = aspect(of: c.frame)
            let w = idealRowHeight * r
            if !current.isEmpty && widthAtIdeal + gap + w > targetWidth * 1.12 {
                rows.append(current)
                current = [(c.id, r)]
                widthAtIdeal = w
            } else {
                widthAtIdeal += (current.isEmpty ? 0 : gap) + w
                current.append((c.id, r))
            }
        }
        if !current.isEmpty { rows.append(current) }

        var out: [String: CGRect] = [:]
        var y = start.y

        for (rowIdx, row) in rows.enumerated() {
            let ratioSum = row.reduce(0.0) { $0 + $1.ratio }
            let usableW = max(100, targetWidth - gap * Double(max(0, row.count - 1)))
            let isShortLastRow = rowIdx == rows.count - 1 && rows.count > 1 && (ratioSum * idealRowHeight < usableW * 0.65)
            let rowH = isShortLastRow ? idealRowHeight : max(64, (usableW / max(0.2, ratioSum)).rounded())

            var x = start.x
            for (i, item) in row.enumerated() {
                let rawW = (rowH * item.ratio).rounded()
                let w = (!isShortLastRow && i == row.count - 1)
                    ? max(48, (start.x + targetWidth - x).rounded())
                    : max(48, rawW)
                out[item.id] = CGRect(x: x.rounded(), y: y.rounded(), width: w, height: rowH.rounded())
                x += w + gap
            }
            y += rowH + gap
        }
        return out
    }
}
