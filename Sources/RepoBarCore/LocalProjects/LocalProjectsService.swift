#if os(macOS)
    import Foundation

    public struct LocalProjectsSnapshot: Equatable, Sendable {
        public let discoveredRepoCount: Int
        public let statuses: [LocalRepoStatus]
        public let syncedStatuses: [LocalRepoStatus]
        public let syncAttemptedStatuses: [LocalRepoStatus]
        public let fetchedPaths: Set<URL>

        public init(
            discoveredRepoCount: Int,
            statuses: [LocalRepoStatus],
            syncedStatuses: [LocalRepoStatus],
            syncAttemptedStatuses: [LocalRepoStatus] = [],
            fetchedPaths: Set<URL> = []
        ) {
            self.discoveredRepoCount = discoveredRepoCount
            self.statuses = statuses
            self.syncedStatuses = syncedStatuses
            self.syncAttemptedStatuses = syncAttemptedStatuses
            self.fetchedPaths = fetchedPaths
        }
    }

    public struct LocalProjectsService {
        public init() {}

        public static func gitExecutableInfo() -> GitExecutableInfo {
            let url = GitExecutableLocator.shared.url
            let (version, error) = GitExecutableLocator.version(at: url)
            return GitExecutableInfo(
                path: url.path,
                version: version,
                error: error,
                isSandboxed: GitExecutableLocator.isSandboxed
            )
        }

        public func discoverRepoRoots(
            rootPath: String,
            maxDepth: Int = LocalProjectsConstants.defaultMaxDepth
        ) -> [URL] {
            let fileManager = FileManager.default
            let expandedRoot = PathFormatter.expandTilde(rootPath)
            let rootURL = URL(fileURLWithPath: expandedRoot, isDirectory: true)
            return self.discoverRepoRoots(rootURL: rootURL, maxDepth: maxDepth, fileManager: fileManager)
        }

        public func discoverRepoRoots(
            rootURL: URL,
            maxDepth: Int = LocalProjectsConstants.defaultMaxDepth
        ) -> [URL] {
            self.discoverRepoRoots(rootURL: rootURL, maxDepth: maxDepth, fileManager: .default)
        }

        private func discoverRepoRoots(rootURL: URL, maxDepth: Int, fileManager: FileManager) -> [URL] {
            let rootURL = (rootURL as NSURL).filePathURL ?? rootURL
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: rootURL.path, isDirectory: &isDirectory),
                  isDirectory.boolValue
            else {
                return []
            }

            return self.findGitRepos(in: rootURL, maxDepth: max(0, maxDepth), fileManager: fileManager)
        }

        public func snapshot(
            rootPath: String,
            maxDepth: Int = LocalProjectsConstants.defaultMaxDepth,
            autoSyncEnabled: Bool,
            maxRepoCount: Int? = nil,
            includeOnlyRepoNames: Set<String>? = nil,
            concurrencyLimit: Int = LocalProjectsConstants.defaultSnapshotConcurrencyLimit
        ) async -> LocalProjectsSnapshot {
            let repos = self.discoverRepoRoots(rootPath: rootPath, maxDepth: maxDepth)
            return await self.snapshot(
                repoRoots: repos,
                autoSyncEnabled: autoSyncEnabled,
                maxRepoCount: maxRepoCount,
                includeOnlyRepoNames: includeOnlyRepoNames,
                concurrencyLimit: concurrencyLimit
            )
        }

        public func snapshot(
            repoRoots: [URL],
            autoSyncEnabled: Bool,
            maxRepoCount: Int? = nil,
            includeOnlyRepoNames: Set<String>? = nil,
            concurrencyLimit: Int = LocalProjectsConstants.defaultSnapshotConcurrencyLimit,
            fetchTargets: Set<URL> = []
        ) async -> LocalProjectsSnapshot {
            let git = LocalGitRunner(background: true)

            guard repoRoots.isEmpty == false else {
                return LocalProjectsSnapshot(discoveredRepoCount: 0, statuses: [], syncedStatuses: [], fetchedPaths: [])
            }

            let filtered = includeOnlyRepoNames.map { allowList in
                repoRoots.filter { allowList.contains($0.lastPathComponent) }
            } ?? repoRoots

            let limitedRepos: [URL] = if let maxRepoCount, maxRepoCount > 0 {
                Array(filtered.prefix(maxRepoCount))
            } else {
                filtered
            }

            let chunkSize = max(1, concurrencyLimit)
            let chunks = stride(from: 0, to: limitedRepos.count, by: chunkSize).map { start in
                Array(limitedRepos[start ..< min(start + chunkSize, limitedRepos.count)])
            }

            struct Processed {
                let status: LocalRepoStatus
                let didSync: Bool
                let didSyncAttempt: Bool
                let didFetch: Bool
            }

            func loadStatus(at repoURL: URL) -> LocalRepoStatus {
                let branch = git.currentBranch(at: repoURL)
                let workingTree = git.status(at: repoURL, fileLimit: LocalProjectsConstants.dirtyFileLimit)
                let isClean = workingTree?.isClean ?? false
                let (ahead, behind) = git.aheadBehind(at: repoURL)
                let syncState = LocalSyncState.resolve(isClean: isClean, ahead: ahead, behind: behind)
                let remote = remoteInfo(at: repoURL, git: git)
                let repoName = remote?.name ?? repoURL.lastPathComponent
                let fullName = remote?.fullName
                let worktreeName = worktreeName(at: repoURL)
                let upstreamBranch = git.upstreamBranch(at: repoURL)
                return LocalRepoStatus(
                    path: repoURL,
                    name: repoName,
                    fullName: fullName,
                    branch: branch,
                    isClean: isClean,
                    aheadCount: ahead,
                    behindCount: behind,
                    syncState: syncState,
                    dirtyCounts: workingTree?.counts,
                    dirtyFiles: workingTree?.files ?? [],
                    worktreeName: worktreeName,
                    upstreamBranch: upstreamBranch
                )
            }

            func fetchPrune(at repoURL: URL) -> Bool {
                (try? git.run(["fetch", "--prune"], in: repoURL)) != nil
            }

            func pullFastForward(at repoURL: URL) -> Bool {
                (try? git.run(["pull", "--ff-only"], in: repoURL)) != nil
            }

            func headSHA(at repoURL: URL) -> String? {
                (try? git.run(["rev-parse", "HEAD"], in: repoURL))
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            }

            var processed: [Processed] = []
            processed.reserveCapacity(limitedRepos.count)

            for chunk in chunks {
                await withTaskGroup(of: Processed.self) { group in
                    for repoURL in chunk {
                        group.addTask {
                            var status = loadStatus(at: repoURL)

                            var didSync = false
                            var didSyncAttempt = false
                            var didFetch = false
                            if fetchTargets.contains(repoURL) {
                                didFetch = fetchPrune(at: repoURL)
                                if didFetch {
                                    status = loadStatus(at: repoURL)
                                }
                            }
                            if autoSyncEnabled, status.isClean, status.branch != "detached" {
                                let before = headSHA(at: repoURL)
                                if pullFastForward(at: repoURL) {
                                    didSyncAttempt = true
                                    let after = headSHA(at: repoURL)
                                    if let before, let after, before != after {
                                        didSync = true
                                        status = loadStatus(at: repoURL)
                                    }
                                }
                            }
                            return Processed(status: status, didSync: didSync, didSyncAttempt: didSyncAttempt, didFetch: didFetch)
                        }
                    }

                    for await item in group {
                        processed.append(item)
                    }
                }
            }

            var statuses = processed.map(\.status)
            let syncedStatuses = processed.filter(\.didSync).map(\.status)
            let syncAttemptedStatuses = processed.filter(\.didSyncAttempt).map(\.status)
            let fetchedPaths = Set(processed.filter(\.didFetch).map(\.status.path))

            statuses.sort { lhs, rhs in
                if lhs.displayName != rhs.displayName {
                    return lhs.displayName < rhs.displayName
                }
                return lhs.path.path < rhs.path.path
            }

            return LocalProjectsSnapshot(
                discoveredRepoCount: repoRoots.count,
                statuses: statuses,
                syncedStatuses: syncedStatuses,
                syncAttemptedStatuses: syncAttemptedStatuses,
                fetchedPaths: fetchedPaths
            )
        }

        private func findGitRepos(in root: URL, maxDepth: Int, fileManager: FileManager) -> [URL] {
            var results: [URL] = []
            var visitedRealPaths: Set<String> = []

            func scan(_ url: URL, depth: Int) {
                let fileURL = (url as NSURL).filePathURL ?? url
                let realURL = fileURL.resolvingSymlinksInPath().standardizedFileURL
                guard visitedRealPaths.insert(realURL.path).inserted else { return }

                if self.isGitRepo(fileURL, fileManager: fileManager) {
                    results.append(fileURL)
                    return
                }

                guard depth < maxDepth else { return }

                let children: [URL]
                do {
                    children = try fileManager.contentsOfDirectory(
                        at: url,
                        includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                        options: [.skipsHiddenFiles]
                    )
                } catch {
                    return
                }

                for child in children {
                    let name = child.lastPathComponent
                    if name.hasPrefix(".") {
                        continue
                    }

                    let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                    if values?.isSymbolicLink == true {
                        var isDirectory: ObjCBool = false
                        guard fileManager.fileExists(atPath: child.path, isDirectory: &isDirectory),
                              isDirectory.boolValue
                        else { continue }
                    } else {
                        guard values?.isDirectory == true else { continue }
                    }

                    scan(child, depth: depth + 1)
                }
            }

            scan(root, depth: 0)
            return results
        }

        private func isGitRepo(_ url: URL, fileManager: FileManager) -> Bool {
            let gitURL = url.appendingPathComponent(".git")
            return fileManager.fileExists(atPath: gitURL.path)
        }
    }

    private struct GitRemote {
        let host: String
        let owner: String
        let name: String

        var fullName: String {
            "\(self.owner)/\(self.name)"
        }

        static func parse(_ value: String) -> GitRemote? {
            if value.contains("://") {
                return self.parseURL(value)
            }
            return self.parseScp(value)
        }

        private static func parseURL(_ value: String) -> GitRemote? {
            guard let url = URL(string: value),
                  let host = url.host
            else { return nil }

            let parts = url.path.split(separator: "/").map(String.init)
            guard parts.count >= 2 else { return nil }

            let owner = parts[parts.count - 2]
            let name = self.stripGitSuffix(parts.last ?? "")
            return GitRemote(host: host, owner: owner, name: name)
        }

        private static func parseScp(_ value: String) -> GitRemote? {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            let parts = trimmed.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return nil }

            let hostPart = parts[0].split(separator: "@").last.map(String.init) ?? parts[0]
            let path = parts[1]
            let pathParts = path.split(separator: "/").map(String.init)
            guard pathParts.count >= 2 else { return nil }

            let owner = pathParts[pathParts.count - 2]
            let name = self.stripGitSuffix(pathParts.last ?? "")
            return GitRemote(host: hostPart, owner: owner, name: name)
        }

        private static func stripGitSuffix(_ value: String) -> String {
            value.hasSuffix(".git") ? String(value.dropLast(4)) : value
        }
    }

    private func remoteInfo(at repoURL: URL, git: LocalGitRunner) -> GitRemote? {
        guard let raw = try? git.run(["remote", "get-url", "origin"], in: repoURL) else {
            return nil
        }

        return GitRemote.parse(raw.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func worktreeName(at repoURL: URL) -> String? {
        let gitPath = repoURL.appendingPathComponent(".git")
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: gitPath.path, isDirectory: &isDirectory),
              isDirectory.boolValue == false,
              let contents = try? String(contentsOf: gitPath, encoding: .utf8) else { return nil }

        let gitdir = contents
            .split(whereSeparator: \.isNewline)
            .lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.hasPrefix("gitdir:") }
            .map { $0.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespaces) }
        guard let gitdir, gitdir.isEmpty == false else { return nil }

        let marker = "/worktrees/"
        guard let range = gitdir.range(of: marker, options: .backwards) else { return nil }

        let name = gitdir[range.upperBound...].split(separator: "/").first
        return name.map(String.init)
    }
#endif
