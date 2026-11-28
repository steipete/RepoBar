import Foundation
@testable import RepoBar
import RepoBarCore
import Testing

struct SessionTests {
    @Test(arguments: [MenuRepoSelection.all, .pinned, .work])
    func `account states without GitHub access use local scope without changing the saved selection`(selection: MenuRepoSelection) {
        let session = Session()
        session.menuRepoSelection = selection

        for account in [AccountState.credentialsUnavailable(nil), .loggedOut, .loggingIn] {
            session.account = account
            #expect(session.effectiveMenuRepoSelection == .local)
            #expect(session.menuRepoSelection == selection)
        }
    }

    @Test(arguments: MenuRepoSelection.allCases)
    func `signed-in account uses the saved menu selection`(selection: MenuRepoSelection) throws {
        let session = Session()
        let identity = try UserIdentity(username: "alice", host: #require(URL(string: "https://github.com")))
        session.account = .loggedIn(identity)
        session.menuRepoSelection = selection

        #expect(session.effectiveMenuRepoSelection == selection)
        #expect(session.menuRepoSelection == selection)
    }

    @Test
    func `menu selection is stored in repository list settings`() {
        let session = Session()
        #expect(session.menuRepoSelection == .all)

        session.menuRepoSelection = .pinned
        #expect(session.settings.repoList.menuRepoSelection == .pinned)

        session.settings.repoList.menuRepoSelection = .work
        #expect(session.menuRepoSelection == .work)
    }
}
