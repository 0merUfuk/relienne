import Foundation

/// Typing to find things. No drawing here, so it can be tested.
public enum Search {
    public static func words(_ query: String) -> [String] { query.split(whereSeparator: \.isWhitespace).map(String.init) }

    /// Every word has to appear somewhere in the thing, in any order. No words matches everything.
    public static func matches(_ r: Record, _ words: [String], also: String? = nil) -> Bool {
        if words.isEmpty { return true }
        let file = r["files"]?.arrayValue?.first?.objectValue?["name"]?.stringValue
        let text = [r.title, r.topic, file, r["quote"]?.stringValue, r["iteration"]?.stringValue, r["text"]?.stringValue,
                    r["source"]?.objectValue?["text"]?.stringValue, also].compactMap { $0 }
        return words.allSatisfy { word in text.contains { $0.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) != nil } }
    }

    /// "Bucket side", "Bucket side v2" and "Bucket side preview" are one picture. A thing called only "Preview" keeps its name.
    public static func baseTitle(_ title: String) -> String {
        title.replacingOccurrences(of: #"(?i)(\s+(v\d+|preview))+$"#, with: "", options: .regularExpression)
    }

    static func version(_ title: String) -> Int {
        guard let tail = title.range(of: #"(?i)\s+v\d+(\s+preview)?$"#, options: .regularExpression) else { return 1 }
        return Int(title[tail].filter(\.isNumber)) ?? 1
    }

    static func isPreview(_ title: String) -> Bool { title.range(of: #"(?i)\s+preview$"#, options: .regularExpression) != nil }

    /// A file a 3D model wears (colour, bumps, shine). Not a picture anyone is looking for.
    public static func isTexture(_ r: Record) -> Bool {
        let file = (r["files"]?.arrayValue?.first?.objectValue?["name"]?.stringValue).map { ($0 as NSString).deletingPathExtension }
        let pattern = #"(?i)(base[ _-]?color|albedo|normal[ _-]?map|[ _-]normal$|roughness|metallic|occlusion|texture[ _-]?\d+$)"#
        return [r.title, file].compactMap { $0 }.contains { $0.range(of: pattern, options: .regularExpression) != nil }
    }
}

/// One picture and its other versions from the same round. `main` is the one to show.
public struct PictureGroup: Sendable, Identifiable {
    public var main: Record
    public var versions: [Record]
    public var id: String { main.id }
}

public struct SearchResults: Sendable {
    /// Decisions and decided pictures that match.
    public var decided: [Record] = []
    /// Every other matching picture, one entry per picture.
    public var pictures: [PictureGroup] = []
    /// Pictures whose own name doesn't say it, but whose round does. Many 3D renders are only called "Preview".
    public var fromRounds: [PictureGroup] = []
    /// Matching texture files, kept out of the way.
    public var textures: [PictureGroup] = []
    public var count: Int { decided.count + pictures.count + fromRounds.count }
    public var isEmpty: Bool { count == 0 && textures.isEmpty }
}

extension Library {
    /// All the versions of a picture, the one to show first: locked, else chosen, else the newest version.
    public func versions(of art: Record) -> [Record] { versionGroups[versionKey(art)] ?? [art] }

    func versionKey(_ r: Record) -> String { "\(r["iteration"]?.stringValue ?? "")|\(Search.baseTitle(r.title).lowercased())" }

    /// Gathers pictures into one entry per picture, newest round first.
    public func grouped(_ art: [Record]) -> [PictureGroup] {
        var seen = Set<String>()
        return art.compactMap { r -> PictureGroup? in
            guard seen.insert(versionKey(r)).inserted else { return nil }
            let all = versions(of: r)
            return PictureGroup(main: all.first ?? r, versions: all)
        }
        .sorted { a, b in
            let (m, n) = (number(a.main), number(b.main))
            return m != n ? m > n : a.main.title.localizedStandardCompare(b.main.title) == .orderedAscending
        }
    }

    public func results(topic: String? = nil, search: String) -> SearchResults {
        let words = Search.words(search)
        guard !words.isEmpty else { return SearchResults() }
        var out = SearchResults()
        out.decided = decided(topic: topic, search: search)
        // What a decided card already shows isn't listed a second time.
        let shown = Set(out.decided.compactMap { pictures(of: $0).first }.map(versionKey))
        let art = pictureRecords.filter { r in
            !shown.contains(versionKey(r)) && (topic == nil || (r.topic ?? "Other") == topic) && Search.matches(r, words)
        }
        let groups = grouped(art)
        // Asking for textures by name shows them like anything else.
        let wanted = words.contains { ["texture", "basecolor", "albedo", "normal", "roughness", "metallic"].contains($0.lowercased()) }
        out.pictures = groups.filter { wanted || !Search.isTexture($0.main) }
        out.textures = groups.filter { !wanted && Search.isTexture($0.main) }
        let named = Set(art.map(versionKey))
        let byRound = pictureRecords.filter { r in
            let key = versionKey(r)
            guard !shown.contains(key), !named.contains(key), topic == nil || (r.topic ?? "Other") == topic, !Search.isTexture(r),
                  let round = r["iteration"]?.stringValue.flatMap({ all[$0]?.title }) else { return false }
            return Search.matches(r, words, also: round)
        }
        out.fromRounds = grouped(byRound)
        return out
    }
}
