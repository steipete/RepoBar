#if DEBUG
    import Foundation
    @testable import RepoBar
    import RepoBarCore
    import Testing

    struct ScreenshotTests {
        @Test
        func `screenshot requires dedicated bundle and explicit flag`() {
            let demo = "com.steipete.repobar.screenshot"
            let normal = SettingsStore.mainAppSuiteName
            #expect(DebugLaunch.destination(bundleID: demo, arguments: ["--screenshot"]) == .screenshot)
            #expect(DebugLaunch.destination(bundleID: normal, arguments: []) == .app)
            #expect(DebugLaunch.destination(bundleID: normal, arguments: ["--screenshot"]) == .invalid)
            #expect(DebugLaunch.destination(bundleID: nil, arguments: ["--screenshot"]) == .invalid)
            #expect(DebugLaunch.destination(bundleID: demo, arguments: []) == .invalid)
            #expect(DebugLaunch.destination(bundleID: demo, arguments: ["--screenshot", "extra"]) == .invalid)
        }

        @MainActor
        @Test
        func `screenshot starts without saved preferences or live services`() throws {
            let name = "RepoBarTests.Screenshot.\(UUID())"
            let defaults = try #require(UserDefaults(suiteName: name))
            defer { defaults.removePersistentDomain(forName: name) }
            var saved = UserSettings()
            saved.localProjects.rootPath = "/fixture"
            saved.repoList.pinnedRepositories = ["demo/ignored"]
            SettingsStore(defaults: defaults).save(saved)

            let state = AppState(screenshotDefaults: defaults)
            #expect(state.session.settings.localProjects.rootPath == nil)
            #expect(state.session.settings.repoList.pinnedRepositories.isEmpty)
            #expect(!state.isStarted)
            #expect(!state.session.hasStoredTokens)
            #expect(state.session.account == .loggedOut)
            #expect(SettingsStore(defaults: defaults).load() == saved)
        }
    }
#endif
