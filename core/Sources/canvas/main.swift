import BoardCommands
import Foundation

let result = Command.run(Array(CommandLine.arguments.dropFirst()), environment: ProcessInfo.processInfo.environment)
if !result.output.isEmpty { print(result.output) }
if !result.error.isEmpty { FileHandle.standardError.write(Data((result.error + "\n").utf8)) }
exit(result.code)
