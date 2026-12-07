import Foundation

public enum RecordKind: String, Sendable, CaseIterable, Codable {
    case item, link, board, placement, frame, purpose
}

public enum ItemType: String, Sendable, CaseIterable {
    case art, decision, note, iteration, need
}

public enum Status: String, Sendable, CaseIterable {
    case candidate, chosen, locked, superseded
}

/// One stored thing. The common fields are typed; everything else stays in `fields`.
public struct Record: Sendable, Equatable {
    public var fields: Fields
    public init(_ fields: Fields) { self.fields = fields }

    public var id: String { fields["id"]?.stringValue ?? "" }
    public var rev: Int { fields["rev"]?.intValue ?? 0 }
    public var type: ItemType? { fields["type"]?.stringValue.flatMap(ItemType.init) }
    public var title: String { fields["title"]?.stringValue ?? "" }
    public var topic: String? { fields["topic"]?.stringValue }
    public var status: Status? { fields["status"]?.stringValue.flatMap(Status.init) }
    public var isArchived: Bool { fields["archived"]?.boolValue ?? false }
    public subscript(_ key: String) -> JSONValue? { fields[key] }
}

/// Who is making a change. The app acts as the owner; agents act as a named session.
public struct Actor: Sendable, Equatable {
    public enum Role: String, Sendable { case owner, session }
    public var role: Role
    public var name: String
    public static let owner = Actor(role: .owner, name: "owner")
    public static func session(_ name: String) -> Actor { Actor(role: .session, name: name) }
}

public enum CoreError: Error, Equatable, CustomStringConvertible {
    case notFound(String)
    case alreadyExists(String)
    /// Someone changed the record since it was read. Read it again, then retry.
    case stale(id: String, expected: Int, current: Int)
    case invalid(String)
    case notAllowed(String)
    case unsupportedFormat(Int)
    case corrupt(String)

    public var description: String {
        switch self {
        case .notFound(let s): "not found: \(s)"
        case .alreadyExists(let s): "already exists: \(s)"
        case .stale(let id, let e, let c): "stale: \(id) is at rev \(c), you edited rev \(e). Read it again."
        case .invalid(let s): "invalid: \(s)"
        case .notAllowed(let s): "not allowed: \(s)"
        case .unsupportedFormat(let v): "this board uses format \(v); this version understands up to \(Product.formatVersion)"
        case .corrupt(let s): "corrupt: \(s)"
        }
    }
}
