import Foundation

enum CLIInstaller {
    static let targets = ["/usr/local/bin/repobar", "/opt/homebrew/bin/repobar"]

    static let commandBuilder = """
    on linkCommand(argv)
        set helperPath to quoted form of (item 1 of argv)
        set commandText to "/bin/mkdir -p /usr/local/bin /opt/homebrew/bin"
        repeat with destination in (rest of argv)
            set targetPath to quoted form of (contents of destination)
            set commandText to commandText & " && /bin/test ! -d " & targetPath & " && /bin/ln -sfh " & helperPath & " " & targetPath
        end repeat
        return commandText
    end linkCommand
    """

    static func process(helperURL: URL) -> Process {
        let script = """
        \(self.commandBuilder)
        on run argv
            do shell script (my linkCommand(argv)) with administrator privileges
        end run
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script, helperURL.path] + self.targets
        return process
    }
}
