@testable import RepoBar
@testable import RepoBarCore
import Testing

struct NotificationRepositoriesTests {
    @Test
    func `preserves first spelling and order`() {
        let repositories = NotificationRepositories(["  Org/One\n", "org/one", "", " \n", "Org/Two", "ORG/ONE"])
        #expect(repositories.names == ["Org/One", "Org/Two"])
    }

    @Test(arguments: [0, 1, 2, 4])
    func `distinguishes failed requests from empty snapshots`(limit: Int) async {
        let repositories = NotificationRepositories(["Org/One", "Org/Empty", "invalid", "Org/Failed", "Org/Last"])
        let results = await repositories.fetch(concurrencyLimit: limit) { owner, name -> [String] in
            switch name {
            case "Failed": throw CancellationError()
            case "Empty": return []
            default: return [owner, name]
            }
        }
        #expect(results == ["Org/One": ["Org", "One"], "Org/Empty": [], "Org/Last": ["Org", "Last"]])
    }

    @Test
    func `batches keep order and partial tail`() {
        let batches = ["one", "two", "three", "four", "five"].repoBarBatches(of: 2)
        #expect(batches.map(Array.init) == [["one", "two"], ["three", "four"], ["five"]])
        #expect([String]().repoBarBatches(of: 2).isEmpty)
    }
}
