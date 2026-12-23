#if DEBUG
    import Foundation
    import RepoBarCore

    struct ScreenshotData {
        let now = Date()
        let selected = "openclaw/openclaw"

        private func ago(_ minutes: Int) -> Date {
            self.now.addingTimeInterval(-60 * Double(minutes))
        }

        /// Public GitHub counts and tags sampled on 2026-12-22. Timings and local state are examples.
        var repositories: [RepositoryDisplayModel] {
            [
                self.repo("steipete/RepoBar", .passing, .init(openIssues: 1, openPulls: 0, stars: 2240, forks: 139), "v0.13.0", 13, ahead: 2),
                self.repo(
                    self.selected,
                    .pending,
                    .init(openIssues: 6347, openPulls: 3586, stars: 396_637, forks: 83253),
                    "v2026.12.18",
                    24,
                    files: ["src/gateway/routes.ts", "docs/channels.md"]
                ),
                self.repo("steipete/summarize", .passing, .init(openIssues: 1, openPulls: 2, stars: 6916, forks: 474), "v0.30.0", 120),
                self.repo("openclaw/Peekaboo", .failing, .init(openIssues: 3, openPulls: 3, stars: 5659, forks: 435), "v4.11.0", 180, behind: 3),
                self.repo("openclaw/mcporter", .passing, .init(openIssues: 0, openPulls: 2, stars: 5179, forks: 376), "v0.19.2", 240),
                self.repo("openclaw/wacli", .passing, .init(openIssues: 4, openPulls: 3, stars: 3016, forks: 416), "v0.30.2", 300)
            ]
        }

        private func repo(
            _ id: String, _ ci: CIStatus, _ stats: RepositoryStats, _ tag: String,
            _ minutes: Int, ahead: Int = 0, behind: Int = 0, files: [String] = []
        ) -> RepositoryDisplayModel {
            let (owner, name) = RepositoryName.split(id)!
            let repo = Repository(
                id: id, name: name, owner: owner, sortOrder: nil, error: nil, rateLimitedUntil: nil,
                ciStatus: ci, ciRunCount: id == self.selected ? 18 : nil, openIssues: stats.openIssues, openPulls: stats.openPulls,
                stars: stats.stars, forks: stats.forks, pushedAt: self.ago(minutes),
                latestRelease: Release(
                    name: tag,
                    tag: tag,
                    publishedAt: self.ago(minutes * 2),
                    url: URL(string: "https://github.com/\(id)/releases/tag/\(tag)")!
                ),
                latestActivity: nil, traffic: nil, heatmap: []
            )
            let local = LocalRepoStatus(
                path: URL(filePath: "/Demo/\(name)"), name: name, fullName: id, branch: ahead > 0 ? "menu-filters" : "main",
                isClean: files.isEmpty, aheadCount: ahead, behindCount: behind,
                syncState: .resolve(isClean: files.isEmpty, ahead: ahead, behind: behind),
                dirtyCounts: LocalDirtyCounts(added: 0, modified: files.count, deleted: 0),
                dirtyFiles: files, upstreamBranch: "origin/main", lastFetchAt: self.ago(8)
            )
            return RepositoryDisplayModel(repo: repo, localStatus: local, now: self.now)
        }

        var heatmap: [HeatmapCell] {
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: self.now)
            return (0 ..< 365).reversed().map { day in
                let value = (day * 119 + day * day * 23) % 379
                return HeatmapCell(date: calendar.date(byAdding: .day, value: -day, to: today)!, count: max(0, value / 19 - 4))
            }
        }

        private let url = URL(string: "https://example.invalid")!
        private func avatar(_ login: String) -> URL {
            URL(string: "repobar-avatar://demo/\(login)")!
        }

        var issues: [RepoIssueSummary] {
            let bug = RepoIssueLabel(name: "bug", colorHex: "FA6A79")
            let feature = RepoIssueLabel(name: "feature", colorHex: "62D9AF")
            let ui = RepoIssueLabel(name: "ui", colorHex: "BA97FF")
            let docs = RepoIssueLabel(name: "docs", colorHex: "63B4FF")
            struct Issue {
                let title: String
                let author: String
                let minutes: Int
                let comments: Int
                let labels: [RepoIssueLabel]
            }
            let rows = [
                Issue(title: "Keep drafts when switching channels", author: "mint-orbit", minutes: 24, comments: 8, labels: [bug, ui]),
                Issue(title: "Preview a schedule in local time", author: "cedar-dot", minutes: 37, comments: 3, labels: [feature]),
                Issue(title: "Show reconnect progress in the sidebar", author: "nova-fern", minutes: 63, comments: 5, labels: [ui, feature]),
                Issue(title: "Add a guide for offline workspaces", author: "opal-kite", minutes: 115, comments: 2, labels: [docs]),
                Issue(title: "Avoid duplicate alerts after sleep", author: "echo-lake", minutes: 170, comments: 6, labels: [bug])
            ]
            return rows.enumerated().map { index, row in
                RepoIssueSummary(
                    number: 10842 - index * 7,
                    title: row.title,
                    url: self.url,
                    updatedAt: self.ago(row.minutes),
                    authorLogin: row.author,
                    authorAvatarURL: self.avatar(row.author),
                    assigneeLogins: [],
                    commentCount: row.comments,
                    labels: row.labels
                )
            }
        }

        var commits: [RepoCommitSummary] {
            [
                ("92ac1be", "Retry dropped connections", "nova-fern", 24),
                ("ab61e82", "Group channel settings by workspace", "mint-orbit", 52),
                ("f33e5da", "Document the new search shortcuts", "opal-kite", 84)
            ].map { sha, message, author, minutes in
                RepoCommitSummary(
                    sha: sha,
                    message: message,
                    url: self.url,
                    authoredAt: self.ago(minutes),
                    authorName: nil,
                    authorLogin: author,
                    authorAvatarURL: self.avatar(author)
                )
            }
        }
    }
#endif
