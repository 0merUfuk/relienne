import Foundation

/// The words after `canvas`. Every command says which options it takes; anything else is refused,
/// so a typo can never be silently ignored.
struct Arguments {
    private(set) var words: [String] = []
    private var options: [String: String] = [:]
    private var flags: Set<String> = []

    static let flagNames: Set<String> = ["json", "dry-run", "lock", "choose", "candidate", "supersede", "done", "archived", "help", "if-stale", "no-models", "quiet", "short"]
    /// Options every command accepts.
    static let everywhere: Set<String> = ["json", "file", "game", "as"]

    init(_ raw: [String]) throws {
        var i = 0
        var onlyWords = false
        while i < raw.count {
            let a = raw[i]
            if !onlyWords && a == "--" { onlyWords = true }
            else if !onlyWords && a.hasPrefix("--") && a.count > 2 {
                let name = String(a.dropFirst(2))
                if Self.flagNames.contains(name) { flags.insert(name) }
                else {
                    guard i + 1 < raw.count else { throw Failure.usage("\(a) needs a value") }
                    guard options[name] == nil else { throw Failure.usage("\(a) is given twice") }
                    options[name] = raw[i + 1]; i += 1
                }
            } else { words.append(a) }
            i += 1
        }
    }

    func allow(_ names: Set<String>, words count: ClosedRange<Int>, _ shape: String) throws {
        let unknown = Set(options.keys).union(flags).subtracting(names).subtracting(Self.everywhere)
        guard unknown.isEmpty else { throw Failure.usage("unknown option --\(unknown.sorted()[0]). Usage: canvas \(shape)") }
        guard count.contains(words.count) else { throw Failure.usage("usage: canvas \(shape)") }
    }

    subscript(_ name: String) -> String? { options[name] }
    func has(_ flag: String) -> Bool { flags.contains(flag) }

    func number(_ name: String) throws -> Double? {
        guard let text = options[name] else { return nil }
        guard let n = Double(text), n.isFinite, abs(n) < 1_000_000 else { throw Failure.usage("--\(name) needs a number, not \"\(text)\"") }
        return n
    }

    func revision() throws -> Int {
        guard let text = options["if-rev"] else { throw Failure.usage("this change needs --if-rev: the rev you read with `canvas get`") }
        guard let n = Int(text), n > 0 else { throw Failure.usage("--if-rev needs a whole number, not \"\(text)\"") }
        return n
    }

    /// Only secure web pages are stored; the app opens nothing else.
    func page() throws -> String? {
        guard let text = options["page"] else { return nil }
        guard let u = URL(string: text), u.scheme == "https", u.host != nil else { throw Failure.usage("--page needs an https:// address") }
        return text
    }
}
