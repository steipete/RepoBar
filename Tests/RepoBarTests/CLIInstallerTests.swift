import Foundation
@testable import RepoBar
import Testing

struct CLIInstallerTests {
    @Test
    func `installer passes paths as arguments`() throws {
        let helper = URL(fileURLWithPath: "/Sample's Folder/RepoBar.app/Contents/MacOS/repobarcli")
        let installer = CLIInstaller.process(helperURL: helper)
        let arguments = try #require(installer.arguments)
        #expect(installer.executableURL?.path == "/usr/bin/osascript")
        #expect(arguments.first == "-e")
        #expect(Array(arguments.dropFirst(2)) == [helper.path] + CLIInstaller.targets)
        let script = try #require(NSAppleScript(source: arguments[1]))
        #expect(script.compileAndReturnError(nil))

        let preview = Process()
        preview.executableURL = installer.executableURL
        let source = CLIInstaller.commandBuilder + "\non run argv\nreturn my linkCommand(argv)\nend run"
        preview.arguments = ["-e", source] + arguments.dropFirst(2)
        let output = Pipe()
        preview.standardOutput = output
        try preview.run()
        preview.waitUntilExit()
        #expect(preview.terminationStatus == 0)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let command = try #require(String(data: data, encoding: .utf8))
        for target in CLIInstaller.targets {
            #expect(command.contains("'/Sample'\\''s Folder/RepoBar.app/Contents/MacOS/repobarcli' '\(target)'"))
        }
    }
}
