import Foundation

/// Repository filter shown above the main menu's repository list; saved in `RepoListSettings`.
public enum MenuRepoSelection: String, CaseIterable, Codable, Hashable, Sendable {
    case all
    case pinned
    case local
    case work

    public var label: String {
        switch self {
        case .all: "All"
        case .pinned: "Pinned"
        case .local: "Local"
        case .work: "Work"
        }
    }

    public var onlyWith: RepositoryOnlyWith {
        switch self {
        case .all, .pinned, .local:
            .none
        case .work:
            RepositoryOnlyWith(requireIssues: true, requirePRs: true)
        }
    }

    public var isPinnedScope: Bool {
        self == .pinned
    }

    public var isLocalScope: Bool {
        self == .local
    }
}
