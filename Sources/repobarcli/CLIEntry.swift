import Commander
import Foundation
import MachO
import RepoBarCore

@main
@MainActor
enum RepoBarCLI {
    static func main() async {
        do {
            try await self.run(arguments: CommandLine.arguments)
        } catch {
            self.handleError(error)
        }
    }

    static func run(arguments: [String]) async throws {
        let argv = CLIArgumentNormalizer.normalize(arguments)
        if argv.dropFirst() == ["--version"] {
            let version = try self.marketingVersion()
            print("\(RepoBarRoot.commandName) \(version)")
            return
        }
        if let helpTarget = HelpTarget.from(argv: argv) {
            printHelp(helpTarget)
            return
        }

        let program = Program(descriptors: [RepoBarRoot.descriptor()])
        let invocation = try program.resolve(arguments: argv)
        var command = try makeCommand(from: invocation)
        try await command.run()
    }

    private static func marketingVersion() throws -> Substring {
        let header = #dsohandle.assumingMemoryBound(to: mach_header_64.self)
        var size: UInt = 0
        let prefix = "MARKETING_VERSION="
        guard let bytes = getsectiondata(header, "__TEXT", "__rb_version", &size),
              let metadata = String(bytes: UnsafeBufferPointer(start: bytes, count: Int(size)), encoding: .utf8),
              let line = metadata.split(whereSeparator: \.isNewline).first(where: { $0.hasPrefix(prefix) }),
              line.count > prefix.count else {
            throw ValidationError("Missing RepoBar version")
        }

        return line.dropFirst(prefix.count)
    }

    static func makeCommand(from invocation: CommandInvocation) throws -> any CommanderRunnableCommand {
        guard let name = invocation.path.last else {
            throw CLIError.unknownCommand("repobar")
        }
        guard let type = commandRegistry[name] else {
            throw CLIError.unknownCommand(name)
        }

        var command = type.init()
        try command.bind(invocation.parsedValues)
        return command
    }

    private static let commandRegistry = Dictionary(uniqueKeysWithValues: RepoBarRoot.commands.map {
        ($0.commandName, $0)
    })

    private static func handleError(_ error: Error) {
        let message: String = switch error {
        case let error as CLIError:
            error.message
        case let error as CommanderProgramError:
            error.description
        case let error as ValidationError:
            error.description
        default:
            error.userFacingMessage
        }
        printError(message)
        exit(1)
    }
}
