import Foundation

/// One definition of every record's fields. The validator and the published JSON Schema both come from here,
/// so they can't drift apart.
public enum Schema {
    public enum FieldType: Sendable { case string, integer, number, boolean, stringList, objectList, object }
    public struct Field: Sendable {
        let name: String; let type: FieldType; let required: Bool; let allowed: [String]?; let note: String
        init(_ name: String, _ type: FieldType, required: Bool = false, allowed: [String]? = nil, _ note: String) {
            self.name = name; self.type = type; self.required = required; self.allowed = allowed; self.note = note
        }
    }

    static let common: [Field] = [
        .init("id", .string, required: true, "lowercase letters, digits and hyphens"),
        .init("rev", .integer, required: true, "goes up by one on every change"),
        .init("format", .integer, required: true, "format version"),
        .init("created", .string, required: true, "ISO 8601"),
        .init("updated", .string, required: true, "ISO 8601"),
        .init("archived", .boolean, "hidden, never deleted"),
    ]

    static func fields(_ kind: RecordKind) -> [Field] {
        switch kind {
        case .item: common + [
            .init("type", .string, required: true, allowed: ItemType.allCases.map(\.rawValue), "what it is"),
            .init("title", .string, required: true, "shown in Library and on cards"),
            .init("topic", .string, "Environment, Tower, Tools…"),
            .init("status", .string, allowed: Status.allCases.map(\.rawValue), "candidate, chosen, locked or superseded"),
            .init("text", .string, "note body"),
            .init("quote", .string, "the owner's own words"),
            .init("page", .string, "link to the page where it was decided"),
            .init("iteration", .string, "iter-NN"),
            .init("art", .stringList, "ids of the pictures a decision is about"),
            .init("files", .objectList, "pictures: fingerprint, name, paths, thumb"),
            .init("decision", .object, "who set the status, when, with which words"),
            .init("date", .string, "the day a round was made, YYYY-MM-DD"),
            .init("decidedOn", .string, "the day the owner decided, YYYY-MM-DD, when imported from older notes"),
            .init("source", .object, "where an imported record was read from: file, line, text"),
            .init("askedBy", .string, "need items: the session that is waiting on the owner"),
            .init("answer", .string, "need items: the owner's answer when closed"),
            .init("notNeeded", .string, "need items: reason this question is no longer needed"),
            .init("decisionId", .string, "need items: id of the decision recorded from this answer"),
            .init("fromNeed", .string, "decision items: id of the question this decision answered"),
        ]
        case .link: common + [
            .init("from", .string, required: true, "item id"),
            .init("to", .string, required: true, "item id"),
            .init("label", .string, required: true, "built from, variant of, replaces…"),
        ]
        case .board: common + [.init("title", .string, required: true, "canvas name")]
        case .purpose: common + [
            .init("title", .string, required: true, "the approach, e.g. Wet the glass"),
            .init("job", .string, required: true, "what it does for the player"),
            .init("topic", .string, "the part of the game"),
            .init("art", .stringList, required: true, "picture ids"),
            .init("status", .string, required: true, allowed: ["candidate", "chosen"], "candidate: suggested; chosen: confirmed by the owner"),
            .init("decision", .object, "who confirmed it, when, with which words"),
        ]
        case .placement: common + [
            .init("item", .string, required: true, "item id (equals the placement id)"),
            .init("x", .number, required: true, "canvas points"),
            .init("y", .number, required: true, "canvas points"),
            .init("width", .number, required: true, "card width"),
            .init("height", .number, "optional card height"),
            .init("z", .number, "optional front-to-back stacking order"),
            .init("tint", .string, "optional sticky note tint"),
        ]
        case .frame: common + [
            .init("title", .string, required: true, "frame name"),
            .init("x", .number, required: true, ""), .init("y", .number, required: true, ""),
            .init("width", .number, required: true, ""), .init("height", .number, required: true, ""),
            .init("style", .string, "optional style: box or cluster"),
            .init("palette", .stringList, "optional hex swatches"),
        ]
        }
    }

    public static func isValidID(_ id: String) -> Bool {
        guard (1...80).contains(id.count), id.first != "-" else { return false }
        return id.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" }
    }

    public static func isValidFingerprint(_ s: String) -> Bool {
        s.count == 64 && s.unicodeScalars.allSatisfy { ("a"..."f").contains($0) || ("0"..."9").contains($0) }
    }

    /// Throws on the first problem. Fields that aren't listed are allowed and preserved.
    public static func validate(_ record: Record, kind: RecordKind) throws {
        if let v = record["format"]?.intValue, v > Product.formatVersion { throw CoreError.unsupportedFormat(v) }
        for f in fields(kind) {
            guard let value = record[f.name], value != .null else {
                if f.required { throw CoreError.invalid("\(kind.rawValue) \(record.id): missing \"\(f.name)\"") }
                continue
            }
            let ok: Bool = switch f.type {
            case .string: value.stringValue != nil
            case .integer: value.intValue != nil
            case .number: value.numberValue != nil
            case .boolean: value.boolValue != nil
            case .stringList: value.arrayValue?.allSatisfy { $0.stringValue != nil } ?? false
            case .objectList: value.arrayValue?.allSatisfy { $0.objectValue != nil } ?? false
            case .object: value.objectValue != nil
            }
            if !ok { throw CoreError.invalid("\(kind.rawValue) \(record.id): \"\(f.name)\" has the wrong type") }
            if let allowed = f.allowed, !allowed.contains(value.stringValue ?? "") {
                throw CoreError.invalid("\(kind.rawValue) \(record.id): \"\(f.name)\" must be one of \(allowed.joined(separator: ", "))")
            }
        }
        guard isValidID(record.id) else { throw CoreError.invalid("bad id \"\(record.id)\"") }
        // These values become file names or are used as references, so they're checked strictly.
        for file in record["files"]?.arrayValue ?? [] {
            guard let o = file.objectValue, let fp = o["fingerprint"]?.stringValue, isValidFingerprint(fp),
                  o["paths"]?.arrayValue?.allSatisfy({ $0.stringValue != nil }) ?? false
            else { throw CoreError.invalid("\(kind.rawValue) \(record.id): each file needs a 64-character fingerprint and a list of paths") }
        }
        for key in ["item", "from", "to"] {
            if let ref = record[key]?.stringValue, !isValidID(ref) { throw CoreError.invalid("bad id \"\(ref)\" in \"\(key)\"") }
        }
        if kind == .item, record.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw CoreError.invalid("title is empty") }
    }

    /// JSON Schema for every record kind.
    public static func jsonSchema() -> JSONValue {
        var defs: Fields = [:]
        for kind in RecordKind.allCases {
            var props: Fields = [:]
            for f in fields(kind) {
                var p: Fields = switch f.type {
                case .string: ["type": "string"]
                case .integer: ["type": "integer"]
                case .number: ["type": "number"]
                case .boolean: ["type": "boolean"]
                case .stringList: ["type": "array", "items": ["type": "string"]]
                case .objectList: ["type": "array", "items": ["type": "object"]]
                case .object: ["type": "object"]
                }
                if let a = f.allowed { p["enum"] = .array(a.map { .string($0) }) }
                if !f.note.isEmpty { p["description"] = .string(f.note) }
                props[f.name] = .object(p)
            }
            defs[kind.rawValue] = ["type": "object", "properties": .object(props),
                                   "required": .array(fields(kind).filter(\.required).map { .string($0.name) }),
                                   "additionalProperties": true]
        }
        return ["$schema": "https://json-schema.org/draft/2020-12/schema", "title": .string("\(Product.name) board format \(Product.formatVersion)"), "$defs": .object(defs)]
    }
}
