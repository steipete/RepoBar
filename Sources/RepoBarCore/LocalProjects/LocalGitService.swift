#if os(macOS)
    import Foundation

    public struct LocalGitBranch: Equatable, Sendable {
        public let name: String
        public let isCurrent: Bool
    }

    public struct LocalGitBranchDetails: Equatable, Sendable {
        public let name: String
        public let isCurrent: Bool
        public let upstream: String?
        public let aheadCount: Int?
        public let behindCount: Int?
        public let lastCommitDate: Date?
        public let lastCommitAuthor: String?
    }

    public struct LocalGitBranchSnapshot: Equatable, Sendable {
        public let branches: [LocalGitBranchDetails]
        public let isDetachedHead: Bool
        public let detachedCommitDate: Date?
        public let detachedCommitAuthor: String?
    }

    public struct LocalGitWorktree: Equatable, Sendable {
        public let path: URL
        public let branch: String?
        public let isCurrent: Bool
        public let upstream: String?
        public let aheadCount: Int?
        public let behindCount: Int?
        public let lastCommitDate: Date?
        public let lastCommitAuthor: String?
        public let dirtyCounts: LocalDirtyCounts?
    }

    public struct LocalGitSyncResult: Equatable, Sendable {
        public let didFetch: Bool
        public let didPull: Bool
        public let didPush: Bool
    }

    public enum LocalGitError: LocalizedError {
        case dirtyWorkingTree
        case missingUpstream
        case detachedHead

        public var errorDescription: String? {
            switch self {
            case .dirtyWorkingTree:
                "Working tree has uncommitted changes."
            case .missingUpstream:
                "No upstream branch configured."
            case .detachedHead:
                "Repository is in detached HEAD state."
            }
        }
    }

    public struct LocalGitService {
        public init() {}

        public func smartSync(at repoURL: URL) throws -> LocalGitSyncResult {
            let git = LocalGitRunner()
            guard git.status(at: repoURL)?.isClean == true else { throw LocalGitError.dirtyWorkingTree }
            guard git.currentBranch(at: repoURL) != "detached" else { throw LocalGitError.detachedHead }
            guard git.upstreamBranch(at: repoURL) != nil else { throw LocalGitError.missingUpstream }

            _ = try git.run(["fetch", "--prune"], in: repoURL)
            var (ahead, behind) = git.aheadBehind(at: repoURL)
            var didPull = false
            if (behind ?? 0) > 0 {
                _ = try git.run(["pull", "--rebase", "--autostash"], in: repoURL)
                didPull = true
                (ahead, behind) = git.aheadBehind(at: repoURL)
            }

            var didPush = false
            if (ahead ?? 0) > 0 {
                _ = try git.run(["push"], in: repoURL)
                didPush = true
            }

            return LocalGitSyncResult(didFetch: true, didPull: didPull, didPush: didPush)
        }

        public func rebaseOntoUpstream(at repoURL: URL) throws {
            let git = LocalGitRunner()
            guard git.status(at: repoURL)?.isClean == true else { throw LocalGitError.dirtyWorkingTree }
            guard git.upstreamBranch(at: repoURL) != nil else { throw LocalGitError.missingUpstream }

            _ = try git.run(["fetch", "--prune"], in: repoURL)
            _ = try git.run(["rebase", "--autostash", "@{u}"], in: repoURL)
        }

        public func hardResetToUpstream(at repoURL: URL) throws {
            let git = LocalGitRunner()
            guard git.upstreamBranch(at: repoURL) != nil else { throw LocalGitError.missingUpstream }

            _ = try git.run(["fetch", "--prune"], in: repoURL)
            _ = try git.run(["reset", "--hard", "@{u}"], in: repoURL)
        }

        public func branches(at repoURL: URL) throws -> [LocalGitBranch] {
            let git = LocalGitRunner()
            let current = git.currentBranch(at: repoURL)
            let raw = try git.run(["branch", "--format=%(refname:short)"], in: repoURL)
            let names = raw.split(whereSeparator: \.isNewline).map { String($0) }
            return names.map { name in
                LocalGitBranch(name: name, isCurrent: name == current)
            }
        }

        public func branchDetails(at repoURL: URL) throws -> LocalGitBranchSnapshot {
            let git = LocalGitRunner()
            let current = git.currentBranch(at: repoURL)
            let isDetached = current == "detached"
            let detachedInfo = isDetached ? lastCommitInfo(for: "HEAD", at: repoURL, git: git) : (nil, nil)
            let raw = try git.run(["branch", "--format=%(refname:short)"], in: repoURL)
            let names = raw.split(whereSeparator: \.isNewline).map { String($0) }
            let branches = names.map { name in
                let upstream = git.upstreamBranch(for: name, at: repoURL)
                let (ahead, behind) = git.aheadBehind(for: name, upstream: upstream, at: repoURL)
                let (date, author) = lastCommitInfo(for: name, at: repoURL, git: git)
                return LocalGitBranchDetails(
                    name: name,
                    isCurrent: name == current,
                    upstream: upstream,
                    aheadCount: ahead,
                    behindCount: behind,
                    lastCommitDate: date,
                    lastCommitAuthor: author
                )
            }
            return LocalGitBranchSnapshot(
                branches: branches,
                isDetachedHead: isDetached,
                detachedCommitDate: detachedInfo.0,
                detachedCommitAuthor: detachedInfo.1
            )
        }

        public func worktrees(at repoURL: URL) throws -> [LocalGitWorktree] {
            let git = LocalGitRunner()
            let raw = try git.run(["worktree", "list", "--porcelain", "-z"], in: repoURL)
            let fields = raw.split(separator: "\0")
            var entries: [LocalGitWorktree] = []
            var currentPath: URL?
            var currentBranch: String?
            var currentIsDetached = false

            func commitEntry() {
                guard let path = currentPath else { return }

                let branch = currentIsDetached ? nil : currentBranch
                let isCurrent = path.standardizedFileURL == repoURL.standardizedFileURL
                let upstream = branch.flatMap { git.upstreamBranch(for: $0, at: repoURL) }
                let (ahead, behind) = git.aheadBehind(for: branch, upstream: upstream, at: repoURL)
                let (lastDate, lastAuthor) = lastCommitInfo(
                    for: branch ?? "HEAD",
                    at: path,
                    git: git
                )
                let dirtyCounts = git.status(at: path)?.counts
                entries.append(LocalGitWorktree(
                    path: path,
                    branch: branch,
                    isCurrent: isCurrent,
                    upstream: upstream,
                    aheadCount: ahead,
                    behindCount: behind,
                    lastCommitDate: lastDate,
                    lastCommitAuthor: lastAuthor,
                    dirtyCounts: dirtyCounts
                ))
                currentPath = nil
                currentBranch = nil
                currentIsDetached = false
            }

            for field in fields {
                if field.hasPrefix("worktree ") {
                    commitEntry()
                    let pathValue = String(field.dropFirst("worktree ".count))
                    currentPath = URL(fileURLWithPath: pathValue, isDirectory: true)
                    continue
                }
                if field.hasPrefix("branch refs/heads/") {
                    currentBranch = String(field.dropFirst("branch refs/heads/".count))
                    continue
                }
                if field == "detached" {
                    currentIsDetached = true
                }
            }
            commitEntry()
            return entries
        }

        public func switchBranch(at repoURL: URL, branch: String) throws {
            let git = LocalGitRunner()
            _ = try git.run(["switch", branch], in: repoURL)
        }

        public func createBranch(at repoURL: URL, name: String) throws {
            let git = LocalGitRunner()
            _ = try git.run(["switch", "-c", name], in: repoURL)
        }

        public func createWorktree(at repoURL: URL, path: URL, branch: String) throws {
            let git = LocalGitRunner()
            _ = try git.run(["worktree", "add", path.path, "-b", branch], in: repoURL)
        }

        public func cloneRepo(remoteURL: URL, to destination: URL) throws {
            let git = LocalGitRunner()
            let parent = destination.deletingLastPathComponent()
            _ = try git.run(["clone", remoteURL.absoluteString, destination.path], in: parent)
        }
    }

    private func lastCommitInfo(
        for ref: String,
        at repoURL: URL,
        git: LocalGitRunner
    ) -> (Date?, String?) {
        guard let output = try? git.run(["log", "-1", "--format=%ct|%an", ref], in: repoURL) else {
            return (nil, nil)
        }

        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return (nil, nil) }

        let parts = trimmed.split(separator: "|", maxSplits: 1).map(String.init)
        guard let timestamp = parts.first.flatMap({ TimeInterval($0) }) else { return (nil, nil) }

        let author = parts.count > 1 ? parts[1] : nil
        return (Date(timeIntervalSince1970: timestamp), author)
    }
#endif
