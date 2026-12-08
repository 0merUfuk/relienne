import BoardCore
import CoreGraphics
import Foundation

public struct CommandResult: Sendable {
    public var output = ""
    public var error = ""
    public var code: Int32 = 0
}

/// How a run ends badly. The exit code tells an agent what to do next.
enum Failure: Error {
    case usage(String)          // 2: the command was written wrong
    case refused(String)        // 1: the board's rules, or something missing
}

/// `canvas`: how agent sessions read and change a board. It always acts as a named session, never as the owner.
public enum Command {
    public static var defaultBoardsFolder: URL {
        // The folder chosen in the app's settings, so both look in the same place.
        if let chosen = UserDefaults(suiteName: "com.omerufuk.gamecanvas")?.string(forKey: "boardsFolder") { return URL(fileURLWithPath: chosen) }
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Game Canvas")
    }

    public static func run(_ arguments: [String], environment: [String: String], boardsFolder: URL = defaultBoardsFolder) -> CommandResult {
        let wantsJSON = arguments.contains("--json")
        var result = CommandResult()
        do {
            var context = Context(environment: environment, boardsFolder: boardsFolder)
            result = try context.dispatch(arguments)
        } catch {
            let (code, name, message): (Int32, String, String) = switch error {
            case Failure.usage(let m): (2, "usage", m + "\nRun `canvas help` to see how.")
            case Failure.refused(let m): (1, "refused", m)
            case CoreError.stale: (3, "stale", "\(error)")
            case CoreError.notFound: (1, "not-found", "\(error)")
            case let e as CoreError: (1, "refused", "\(e)")
            default: (1, "failed", error.localizedDescription)
            }
            result.code = code
            if wantsJSON { result.output = json(["error": .object(["code": .string(name), "message": .string(message)])]) }
            else { result.error = "canvas: " + message }
        }
        return result
    }

    static func json(_ fields: Fields) -> String {
        String(decoding: (try? JSONValue.encoder(pretty: true).encode(fields)) ?? Data("{}".utf8), as: UTF8.self)
    }
}
