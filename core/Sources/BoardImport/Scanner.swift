import BoardCore
import CryptoKit
import Foundation

public enum Scanner {
    static let pictureTypes = Media.pictureTypes

    /// What a round holds at its top: pictures and videos, and one file per 3D model whatever formats it was saved in.
    static func roundFiles(_ entries: [URL]) -> [URL] {
        func rank(_ u: URL) -> Int { Media.modelTypes.firstIndex(of: u.pathExtension.lowercased()) ?? .max }
        var models: [String: URL] = [:]
        var others: [URL] = []
        for file in entries {
            switch Media(fileExtension: file.pathExtension) {
            case .model:
                let name = file.deletingPathExtension().lastPathComponent
                if models[name].map({ rank(file) < rank($0) }) ?? true { models[name] = file }
            case .picture, .video: others.append(file)
            case nil: continue
            }
        }
        return (others + models.values).sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Every copy of the game folder on this Mac: itself and its git worktrees, newest commit first. Read-only.
    public static func sources(forGame folder: URL) -> [GameSource] {
        let folder = folder.standardizedFileURL
        func git(_ args: [String], _ at: URL) -> String? {
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/git"); p.arguments = ["--no-optional-locks", "-C", at.path] + args
            let out = Pipe(); p.standardOutput = out; p.standardError = Pipe()
            guard (try? p.run()) != nil else { return nil }
            let data = out.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
            return p.terminationStatus == 0 ? String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines) : nil
        }
        var places: [(folder: URL, label: String)] = [(folder, "this folder")]
        if let prefix = git(["rev-parse", "--show-prefix"], folder), let list = git(["worktree", "list", "--porcelain"], folder) {
            places = []
            for block in list.components(separatedBy: "\n\n") {
                let lines = block.components(separatedBy: "\n")
                guard let path = lines.first(where: { $0.hasPrefix("worktree ") })?.dropFirst(9), !lines.contains(where: { $0.hasPrefix("prunable") }) else { continue }
                let branch = lines.first { $0.hasPrefix("branch ") }.map { String($0.dropFirst(7)).replacingOccurrences(of: "refs/heads/", with: "") }
                places.append((URL(fileURLWithPath: String(path)).appendingPathComponent(prefix).standardizedFileURL, readableLabel(branch)))
            }
        }
        let fm = FileManager.default
        return places.compactMap { place -> (Int, GameSource)? in
            let gen = place.folder.appendingPathComponent("gen-contents")
            guard fm.fileExists(atPath: gen.path) else { return nil }
            let log = place.folder.appendingPathComponent("docs/direction-log.md")
            let when = git(["log", "-1", "--format=%ct", "--", "."], place.folder).flatMap { Int($0) } ?? 0
            return (when, GameSource(label: place.label, genContents: gen, log: fm.fileExists(atPath: log.path) ? log : nil))
        }
        .sorted { $0.0 > $1.0 }.map(\.1)
    }

    /// What looking at one picture file gave.
    enum Reading { case picture(String), placeholder, later }

    /// Reads every source and merges them. The same picture or the same log entry in two copies counts once.
    /// Nothing is written anywhere.
    public static func scan(_ sources: [GameSource], progress: (@Sendable (String) -> Void)? = nil) throws -> ImportPlan {
        try scan(sources, progress: progress) { file in
            isPlaceholder(file) ? .placeholder : .picture(try Workspace.fingerprint(of: file))
        }
    }

    static func scan(_ sources: [GameSource], progress: (@Sendable (String) -> Void)? = nil,
                     read: (URL) throws -> Reading) throws -> ImportPlan {
        let fm = FileManager.default
        var iterations: [Int: IterationPlan] = [:]
        var decisions: [String: DecisionPlan] = [:]
        var order: [String] = []
        var placeholders = Set<String>()
        func add(_ d: DecisionPlan) { if decisions[d.id] == nil { decisions[d.id] = d; order.append(d.id) } }

        for source in sources {
            progress?("Reading \(source.label)…")
            let folders = (try? fm.contentsOfDirectory(at: source.genContents, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
            for folder in folders.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                guard let m = Text.first(#"^iter-(\d+)$"#, folder.lastPathComponent), let number = Int(m[1]!) else { continue }
                let entries = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
                let files = roundFiles(entries)
                let parsed = Notes.parse(folder: folder, number: number)
                var plan = iterations[number] ?? IterationPlan(number: number, title: parsed.title, topic: Text.topic(parsed.title),
                                                              date: parsed.date, notes: parsed.summary, pictures: [], skippedInSubfolders: 0)
                var nested = 0
                if let all = fm.enumerator(at: folder, includingPropertiesForKeys: nil) {
                    for case let u as URL in all where pictureTypes.contains(u.pathExtension.lowercased()) && u.deletingLastPathComponent().standardizedFileURL.path != folder.standardizedFileURL.path {
                        // Reference inputs aren't rounds of their own, so they aren't counted as left out.
                        if !u.pathComponents.contains("_inputs") { nested += 1 }
                    }
                }
                plan.skippedInSubfolders = max(plan.skippedInSubfolders, nested)
                var byName: [String: String] = [:]
                for file in files {
                    let fp: String
                    switch try read(file) {
                    case .picture(let found): fp = found
                    case .placeholder: placeholders.insert(file.path); continue
                    case .later: continue
                    }
                    let name = (file.lastPathComponent as NSString).deletingPathExtension
                    // A note naming "03-blue" means the picture, if a model or video shares the name.
                    if byName[name] == nil || Media(fileExtension: file.pathExtension) == .picture { byName[name] = fp }
                    if let i = plan.pictures.firstIndex(where: { $0.fingerprint == fp }) {
                        if !plan.pictures[i].urls.contains(file) { plan.pictures[i].urls.append(file) }
                    } else { plan.pictures.append(PicturePlan(fingerprint: fp, name: file.lastPathComponent, urls: [file])) }
                }
                iterations[number] = plan

                if let notes = try? String(contentsOf: folder.appendingPathComponent("_notes.md"), encoding: .utf8) {
                    for (index, line) in notes.split(separator: "\n", omittingEmptySubsequences: false).map(String.init).enumerated() {
                        guard let d = DecisionLine.parse(line, files: files.map(\.lastPathComponent)) else { continue }
                        add(DecisionPlan(id: id("notes", plan.id, line), title: plan.title, status: d.status, date: d.date, quote: d.quote,
                                         page: Text.page(notes), iteration: plan.id, topic: plan.topic, picks: d.picks.compactMap { byName[$0] },
                                         sourceFile: "\(plan.id)/_notes.md (\(source.label))", sourceLine: index + 1, text: line, doubt: d.doubt))
                    }
                }
            }
        }
        // Log entries come after the notes, so they can point out likely repeats.
        let fromNotes = decisions.values.filter { $0.isClear }
        for source in sources {
            guard let url = source.log, let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            for e in Log.parse(text) {
                var doubt = e.doubt
                if doubt == nil, let it = e.iteration, fromNotes.contains(where: { $0.iteration == it && $0.date == e.date }) {
                    doubt = "it may repeat the \(it) decision, which names the pictures"
                }
                add(DecisionPlan(id: id("log", e.date ?? "", e.text), title: e.title, status: e.status, date: e.date, quote: e.quote,
                                 page: e.page, iteration: e.iteration, topic: Text.topic(e.title), picks: [],
                                 sourceFile: "direction-log.md (\(source.label))", sourceLine: e.line, text: e.text, doubt: doubt))
            }
        }
        // A later note can say it replaces an earlier round's choice. Flag the earlier one.
        var replacedBy: [String: String] = [:]
        for d in decisions.values {
            guard let own = d.iteration else { continue }
            for sentence in d.text.replacingOccurrences(of: #"(?<=\.)\s+(?=[A-Z])"#, with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}")
            where Text.has(#"supersedes|\breplaces\b"#, sentence) {
                for m in Text.matches(#"\biter-\d{2,3}\b"#, sentence) where m[0]! != own && number(m[0]!) < number(own) { replacedBy[m[0]!] = own }
            }
        }
        for (id, d) in decisions where d.doubt == nil && d.sourceFile.hasPrefix("iter-") {
            if let own = d.iteration, let later = replacedBy[own] { decisions[id]!.doubt = "a later decision (\(later)) says it replaces some of this" }
        }
        let sorted = order.compactMap { decisions[$0] }.sorted { (a, b) in
            (a.date ?? "", a.iteration ?? "", a.sourceLine) > (b.date ?? "", b.iteration ?? "", b.sourceLine)
        }
        return ImportPlan(sources: sources, iterations: iterations.values.filter { !$0.pictures.isEmpty }.sorted { $0.number > $1.number },
                          decisions: sorted, placeholders: placeholders.count)
    }

    /// "claude/code-game-kickoff-981e1f" → "session: code game kickoff"
    static func readableLabel(_ branch: String?) -> String {
        guard let branch else { return "detached copy" }
        guard branch.hasPrefix("claude/") else { return branch == "main" ? "main copy" : "branch: \(branch)" }
        let name = branch.dropFirst(7).replacingOccurrences(of: #"-[0-9a-f]{6}$"#, with: "", options: .regularExpression)
        return "session: " + name.replacingOccurrences(of: "-", with: " ")
    }

    static func number(_ iteration: String) -> Int { Int(iteration.dropFirst(5)) ?? 0 }

    static func isPlaceholder(_ file: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: file) else { return false }
        defer { try? h.close() }
        return (try? h.read(upToCount: 40))?.starts(with: Data("version https://git-lfs".utf8)) ?? false
    }

    /// The same words always give the same id, so importing twice adds nothing twice.
    static func id(_ kind: String, _ context: String, _ text: String) -> String {
        let normalised = text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let hash = SHA256.hash(data: Data("\(kind)|\(context)|\(normalised)".utf8)).map { String(format: "%02x", $0) }.joined()
        return "decision-" + hash.prefix(20)
    }
}
