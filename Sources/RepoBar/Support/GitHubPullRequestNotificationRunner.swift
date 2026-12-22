import Foundation
import RepoBarCore

@MainActor
final class GitHubPullRequestNotificationRunner {
    private let snapshotStore: GitHubPullRequestNotificationSnapshotStore
    private let logger = RepoBarLogging.logger("GitHubNotifications")

    init(snapshotStore: GitHubPullRequestNotificationSnapshotStore = GitHubPullRequestNotificationSnapshotStore()) {
        self.snapshotStore = snapshotStore
    }

    func process(
        settings: GitHubPullRequestNotificationSettings,
        pinnedRepositories: [String],
        github: GitHubClient,
        concurrencyLimit: Int
    ) async {
        guard settings.enabled else { return }

        let repositories = NotificationRepositories(pinnedRepositories)
        guard repositories.names.isEmpty == false else {
            self.snapshotStore.save(GitHubPullRequestNotificationSnapshotState())
            return
        }

        let refreshStartedAt = Date()
        let pullRequestsByRepository = await repositories.fetch(concurrencyLimit: concurrencyLimit) { owner, name in
            try await github.recentPullRequests(
                owner: owner,
                name: name,
                limit: 20,
                state: .all,
                includeCommentCounts: settings.comments
            )
        }

        let previousState = self.snapshotStore.load()
        let result = GitHubPullRequestNotificationDetector.events(
            for: pullRequestsByRepository,
            previousState: previousState,
            settings: settings,
            trackedRepositoryFullNames: repositories.names,
            observedAt: refreshStartedAt
        )
        self.snapshotStore.save(result.state)

        self.logger.debug(
            "GitHub PR notification refresh: repos=\(pullRequestsByRepository.count), previousRepos=\(previousState.repositories.count), events=\(result.events.count)"
        )
        if result.events.isEmpty == false {
            self.logger.info("GitHub PR notification events detected: \(result.events.count)")
        }

        for event in result.events {
            await RepoBarNotifier.shared.notify(Self.notification(for: event, clickAction: settings.clickAction))
        }
    }

    func resetSnapshots() {
        self.snapshotStore.clear()
    }

    private static func notification(
        for event: GitHubPullRequestNotificationEvent,
        clickAction: GitHubPullRequestNotificationClickAction
    ) -> RepoBarNotification {
        RepoBarNotification(
            identifier: event.id,
            title: self.notificationTitle(for: event),
            body: self.notificationBody(for: event),
            url: event.url,
            clickAction: clickAction,
            issueNavigatorMatch: self.issueNavigatorMatch(for: event)
        )
    }

    private static func issueNavigatorMatch(for event: GitHubPullRequestNotificationEvent) -> GitHubReferenceMatch {
        GitHubReferenceMatch(
            query: .repositoryIssueNumber(
                repositoryFullName: event.repositoryFullName,
                number: event.pullRequestNumber
            ),
            title: event.title,
            url: event.url,
            repositoryFullName: event.repositoryFullName,
            kind: .pullRequest,
            state: nil,
            createdAt: nil,
            updatedAt: Date()
        )
    }

    private static func notificationTitle(for event: GitHubPullRequestNotificationEvent) -> String {
        switch event.kind {
        case .newPullRequest:
            "New PR in \(event.repositoryFullName)"
        case .pullRequestUpdated:
            "PR updated in \(event.repositoryFullName)"
        case .reviewRequested:
            "Review requested in \(event.repositoryFullName)"
        case .newComment:
            "New comment in \(event.repositoryFullName)"
        }
    }

    private static func notificationBody(for event: GitHubPullRequestNotificationEvent) -> String {
        let title = "#\(event.pullRequestNumber) \(event.title)"
        guard let detail = event.detail, detail.isEmpty == false else {
            return title
        }

        return "\(title)\n\(detail)"
    }
}
