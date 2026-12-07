import Foundation

/// Where a record lives inside the board package.
public enum Ref: Sendable, Equatable {
    case item(String), link(String), board(String), purpose(String)
    case placement(board: String, item: String)
    case frame(board: String, id: String)

    public var kind: RecordKind {
        switch self { case .item: .item; case .link: .link; case .board: .board; case .placement: .placement; case .frame: .frame; case .purpose: .purpose }
    }
    public var id: String {
        switch self { case .item(let i), .link(let i), .board(let i), .purpose(let i): i; case .placement(_, let i): i; case .frame(_, let i): i }
    }
    public var path: String {
        switch self {
        case .item(let i): "items/\(i).json"
        case .link(let i): "links/\(i).json"
        case .purpose(let i): "purposes/\(i).json"
        case .board(let b): "boards/\(b)/board.json"
        case .placement(let b, let i): "boards/\(b)/place/\(i).json"
        case .frame(let b, let i): "boards/\(b)/frames/\(i).json"
        }
    }
    var boardID: String? { switch self { case .board(let b): b; case .placement(let b, _): b; case .frame(let b, _): b; default: nil } }

    public init?(path: String) {
        let p = path.split(separator: "/").map(String.init)
        guard let last = p.last, last.hasSuffix(".json") else { return nil }
        let name = String(last.dropLast(5))
        switch (p.first, p.count) {
        case ("items", 2): self = .item(name)
        case ("links", 2): self = .link(name)
        case ("purposes", 2): self = .purpose(name)
        case ("boards", 3) where name == "board": self = .board(p[1])
        case ("boards", 4) where p[2] == "place": self = .placement(board: p[1], item: name)
        case ("boards", 4) where p[2] == "frames": self = .frame(board: p[1], id: name)
        default: return nil
        }
    }

    /// Ids become file names, so they are checked before any path is built from them.
    func checkIDs() throws {
        for part in [id, boardID].compactMap({ $0 }) where !Schema.isValidID(part) { throw CoreError.invalid("bad id \"\(part)\"") }
    }
}
