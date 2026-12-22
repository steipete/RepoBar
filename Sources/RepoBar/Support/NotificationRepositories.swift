import Foundation
import RepoBarCore

struct NotificationRepositories {
    let names: [String]

    init(_ fullNames: [String]) {
        var seen = Set<String>()
        self.names = fullNames.compactMap { name in
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { return nil }

            return trimmed
        }
    }

    func fetch<Item: Sendable>(
        concurrencyLimit: Int,
        load: @escaping @Sendable (_ owner: String, _ name: String) async throws -> [Item]
    ) async -> [String: [Item]] {
        var result: [String: [Item]] = [:]
        for batch in self.names.repoBarBatches(of: max(1, concurrencyLimit)) {
            await withTaskGroup(of: (String, [Item])?.self) { group in
                for fullName in batch {
                    guard let parts = RepositoryName.split(fullName) else { continue }

                    group.addTask {
                        // A missing key preserves the previous snapshot. An empty result replaces it.
                        guard let items = try? await load(parts.owner, parts.name) else { return nil }

                        return (fullName, items)
                    }
                }

                for await case let (fullName, items)? in group {
                    result[fullName] = items
                }
            }
        }
        return result
    }
}
