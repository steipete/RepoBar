import Foundation
import RepoBarCore

@MainActor
final class GitHubReleaseNotificationRunner {
    private static let minimumPollInterval: TimeInterval = 15 * 60

    private let snapshotStore: GitHubReleaseNotificationSnapshotStore
    private let logger = RepoBarLogging.logger("GitHubNotifications")

    init(snapshotStore: GitHubReleaseNotificationSnapshotStore = GitHubReleaseNotificationSnapshotStore()) {
        self.snapshotStore = snapshotStore
    }

    func process(
        settings: GitHubReleaseNotificationSettings,
        pinnedRepositories: [String],
        github: GitHubClient,
        concurrencyLimit: Int
    ) async {
        guard settings.enabled else { return }

        let repositories = NotificationRepositories(pinnedRepositories)
        guard repositories.names.isEmpty == false else {
            self.snapshotStore.save(GitHubReleaseNotificationSnapshotState())
            return
        }

        let refreshStartedAt = Date()
        let previousState = self.snapshotStore.load()
        guard GitHubReleaseNotificationDetector.shouldPoll(
            previousState: previousState,
            now: refreshStartedAt,
            minimumInterval: Self.minimumPollInterval
        ) else {
            self.logger.debug("Skipping GitHub release notification refresh; last poll is still fresh")
            return
        }

        let releasesByRepository = await repositories.fetch(concurrencyLimit: concurrencyLimit) { owner, name in
            try await github.recentReleases(owner: owner, name: name, limit: 20)
        }

        let result = GitHubReleaseNotificationDetector.events(
            for: releasesByRepository,
            previousState: previousState,
            settings: settings,
            trackedRepositoryFullNames: repositories.names,
            observedAt: refreshStartedAt
        )
        var nextState = result.state
        nextState.lastCheckedAt = refreshStartedAt
        self.snapshotStore.save(nextState)

        self.logger.debug(
            "GitHub release notification refresh: repos=\(releasesByRepository.count), previousRepos=\(previousState.repositories.count), events=\(result.events.count)"
        )
        if result.events.isEmpty == false {
            self.logger.info("GitHub release notification events detected: \(result.events.count)")
        }

        for event in result.events {
            await RepoBarNotifier.shared.notify(Self.notification(for: event))
        }
    }

    func resetSnapshots() {
        self.snapshotStore.clear()
    }

    private static func notification(for event: GitHubReleaseNotificationEvent) -> RepoBarNotification {
        RepoBarNotification(
            identifier: event.id,
            title: self.notificationTitle(for: event),
            body: self.notificationBody(for: event),
            url: event.url,
            clickAction: .openInBrowser
        )
    }

    private static func notificationTitle(for event: GitHubReleaseNotificationEvent) -> String {
        event.isPrerelease
            ? "New pre-release in \(event.repositoryFullName)"
            : "New release in \(event.repositoryFullName)"
    }

    private static func notificationBody(for event: GitHubReleaseNotificationEvent) -> String {
        let trimmedName = event.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedName.isEmpty == false, trimmedName != event.tag else {
            return event.tag
        }

        return "\(trimmedName) (\(event.tag))"
    }
}
