import BoardCore
import Foundation

/// A copy of the game's files: the main checkout or one session's worktree.
public struct GameSource: Sendable, Equatable {
    public var label: String
    public var genContents: URL
    public var log: URL?
    public init(label: String, genContents: URL, log: URL? = nil) { self.label = label; self.genContents = genContents; self.log = log }
}

public struct PicturePlan: Sendable, Equatable, Identifiable {
    public var id: String { fingerprint }
    public var fingerprint: String
    public var name: String            // file name
    public var urls: [URL]             // every place the same picture was found, newest copy first
    public var media: Media { Media(fileExtension: (name as NSString).pathExtension) ?? .picture }
}

public struct IterationPlan: Sendable, Equatable, Identifiable {
    public var number: Int
    public var id: String { String(format: "iter-%02d", number) }
    public var title: String
    public var topic: String
    public var date: String?
    public var notes: String?
    public var pictures: [PicturePlan]
    /// Pictures in subfolders (working crops, review sheets), which aren't imported.
    public var skippedInSubfolders: Int
}

public struct DecisionPlan: Sendable, Equatable, Identifiable {
    public var id: String
    public var title: String
    public var status: Status
    public var date: String?
    public var quote: String?
    public var page: String?
    public var iteration: String?
    public var topic: String
    /// Fingerprints of the pictures the text names. Empty means the text didn't name any.
    public var picks: [String]
    public var sourceFile: String      // path as shown to the owner, with the copy it came from
    public var sourceLine: Int
    public var text: String            // the original words, unchanged
    /// nil means the importer read it cleanly. Otherwise why the owner should look.
    public var doubt: String?
    public init(id: String, title: String, status: Status, date: String?, quote: String?, page: String?, iteration: String?,
                topic: String, picks: [String], sourceFile: String, sourceLine: Int, text: String, doubt: String?) {
        self.id = id; self.title = title; self.status = status; self.date = date; self.quote = quote; self.page = page
        self.iteration = iteration; self.topic = topic; self.picks = picks; self.sourceFile = sourceFile
        self.sourceLine = sourceLine; self.text = text; self.doubt = doubt
    }
    public var isClear: Bool { doubt == nil }
    public var readableText: String { Text.quoted(text) }
    /// Ticked before the owner looks. A clear shape doesn't mean a choice still holds: older choices are often
    /// replaced later without saying so. So only clear records that name their pictures, or are locks, start ticked.
    public var startsTicked: Bool { isClear && (!picks.isEmpty || status == .locked) }
}

public struct ImportPlan: Sendable {
    public var sources: [GameSource]
    public var iterations: [IterationPlan]
    public var decisions: [DecisionPlan]
    /// Files named like pictures that are only git-lfs placeholders.
    public var placeholders = 0
    public init(sources: [GameSource], iterations: [IterationPlan], decisions: [DecisionPlan], placeholders: Int = 0) {
        self.sources = sources; self.iterations = iterations; self.decisions = decisions; self.placeholders = placeholders
    }
    public var pictureCount: Int { Set(iterations.flatMap { $0.pictures.map(\.fingerprint) }).count }
}
