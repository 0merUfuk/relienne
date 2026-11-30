import Foundation

public struct Query: Sendable {
    public var type: ItemType?
    public var topic: String?
    public var status: Status?
    public var text: String?
    public var includeArchived = false
    public init(type: ItemType? = nil, topic: String? = nil, status: Status? = nil, text: String? = nil, includeArchived: Bool = false) {
        self.type = type; self.topic = topic; self.status = status; self.text = text; self.includeArchived = includeArchived
    }
}

extension Workspace {
    /// Items that match, newest change first. Unreadable files are left out here and reported by `check()`.
    public func find(_ q: Query = Query()) throws -> [Record] {
        records(under: "items").compactMap { try? readIfPresent($0) }.filter { r in
            if !q.includeArchived && r.isArchived { return false }
            if let t = q.type, r.type != t { return false }
            if let t = q.topic, r.topic?.caseInsensitiveCompare(t) != .orderedSame { return false }
            if let s = q.status, r.status != s { return false }
            if let text = q.text, ![r.title, r["text"]?.stringValue, r["quote"]?.stringValue, r["iteration"]?.stringValue]
                .compactMap({ $0 }).contains(where: { $0.localizedCaseInsensitiveContains(text) }) { return false }
            return true
        }
        .sorted { ($0["updated"]?.stringValue ?? "", $0.id) > ($1["updated"]?.stringValue ?? "", $1.id) }
    }

    /// Every record file below a folder of the board.
    func records(under folder: String) -> [Ref] {
        let root = url.appendingPathComponent(folder)
        guard let names = FileManager.default.enumerator(atPath: root.path) else { return [] }
        return names.compactMap { ($0 as? String).flatMap { Ref(path: "\(folder)/\($0)") } }
    }

    /// The cards currently on a canvas.
    public func cards(on board: String) -> [Record] {
        records(under: "boards/\(board)/place").compactMap { try? readIfPresent($0) }.filter { !$0.isArchived }
    }
}
