#if os(macOS)
    import Foundation

    struct LocalGitRunner {
        var background = false

        func run(_ arguments: [String], in directory: URL) throws -> String {
            let result = try GitProcessRunner.run(
                arguments,
                in: directory,
                environment: self.background ? Self.backgroundEnvironment() : nil,
                timeout: self.background ? LocalProjectsConstants.gitCommandTimeout : nil
            )
            guard result.terminationStatus == 0 else {
                throw LocalGitRunnerError.commandFailed(output: result.stdout, error: result.stderr)
            }

            return result.stdout
        }

        private static func backgroundEnvironment() -> [String: String] {
            var environment = ProcessInfo.processInfo.environment
            environment["GIT_TERMINAL_PROMPT"] = "0"
            environment["GIT_OPTIONAL_LOCKS"] = "0"
            return environment
        }

        func currentBranch(at repoURL: URL) -> String {
            guard let raw = try? self.run(["rev-parse", "--abbrev-ref", "HEAD"], in: repoURL) else {
                return "unknown"
            }

            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed == "HEAD" ? "detached" : trimmed
        }

        func upstreamBranch(for branch: String = "", at repoURL: URL) -> String? {
            let args = ["rev-parse", "--abbrev-ref", "--symbolic-full-name", "\(branch)@{u}"]
            guard let raw = try? self.run(args, in: repoURL) else { return nil }

            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }

        func aheadBehind(
            for branch: String? = "HEAD",
            upstream: String? = "@{u}",
            at repoURL: URL
        ) -> (ahead: Int?, behind: Int?) {
            guard let upstream, let branch,
                  let output = try? self.run(["rev-list", "--left-right", "--count", "\(upstream)...\(branch)"], in: repoURL)
            else { return (nil, nil) }

            let parts = output.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" })
            guard parts.count >= 2, let behind = Int(parts[0]), let ahead = Int(parts[1]) else { return (nil, nil) }

            return (ahead, behind)
        }

        func status(at repoURL: URL, fileLimit: Int = 0) -> GitWorkingTreeStatus? {
            guard let output = try? self.run(["status", "--porcelain"], in: repoURL) else { return nil }

            return GitWorkingTreeStatus(output, fileLimit: fileLimit)
        }
    }

    struct GitWorkingTreeStatus {
        let isClean: Bool
        let counts: LocalDirtyCounts?
        let files: [String]

        init(_ output: String, fileLimit: Int) {
            // Even an unrecognized nonempty status must block automatic sync.
            self.isClean = output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            var added: Set<String> = []
            var modified: Set<String> = []
            var deleted: Set<String> = []
            var files: [String] = []

            for line in output.split(whereSeparator: \.isNewline) {
                let status = line.prefix(2)
                var path = line.dropFirst(3).trimmingCharacters(in: .whitespacesAndNewlines)
                if let arrow = path.range(of: " -> ") {
                    path = String(path[arrow.upperBound...])
                }
                guard !path.isEmpty else { continue }

                if status.contains("D") {
                    deleted.insert(path)
                } else if status == "??" || status.contains("A") {
                    added.insert(path)
                } else if status.contains(where: { "MRCTU".contains($0) }) {
                    modified.insert(path)
                } else {
                    continue
                }

                if files.count < fileLimit {
                    files.append(path)
                }
            }

            let counts = LocalDirtyCounts(added: added.count, modified: modified.count, deleted: deleted.count)
            self.counts = counts.isEmpty ? nil : counts
            self.files = files
        }
    }

    private enum LocalGitRunnerError: LocalizedError {
        case commandFailed(output: String, error: String)

        var errorDescription: String? {
            switch self {
            case let .commandFailed(output, error):
                let message = error.trimmingCharacters(in: .whitespacesAndNewlines)
                if message.isEmpty == false {
                    return message
                }
                let fallback = output.trimmingCharacters(in: .whitespacesAndNewlines)
                return fallback.isEmpty ? "Git command failed." : fallback
            }
        }
    }
#endif
