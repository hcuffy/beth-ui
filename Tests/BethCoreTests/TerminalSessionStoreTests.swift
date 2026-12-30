import BethCore
import Foundation
import Testing

@MainActor
struct TerminalSessionStoreTests {
    private func makeStore() -> TerminalSessionStore {
        let suiteName = "beth-terminal-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        defaults.removePersistentDomain(forName: suiteName)
        return TerminalSessionStore(userDefaults: defaults)
    }

    @Test func openTabSelectsItAndShowsDrawer() {
        let store = makeStore()
        let identifier = store.openTab(TerminalTabRequest(workingDirectory: "/work/alpha-service"))
        #expect(store.selectedTabId == identifier)
        #expect(store.tabs.first?.title == "alpha-service")
        #expect(store.isDrawerVisible)
    }

    @Test func closingSelectedTabSelectsNeighbourAndHidesDrawerWhenEmpty() {
        let store = makeStore()
        let first = store.openTab(TerminalTabRequest(workingDirectory: "/work/one"))
        let second = store.openTab(TerminalTabRequest(workingDirectory: "/work/two"))
        store.closeTab(id: second)
        #expect(store.selectedTabId == first)
        store.requestCloseSelectedTab()
        #expect(store.tabs.isEmpty)
        #expect(store.selectedTabId == nil)
        #expect(store.isDrawerVisible == false)
    }

    @Test func drawerHeightIsClampedAndPersisted() {
        let suiteName = "beth-terminal-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = TerminalSessionStore(userDefaults: defaults)
        #expect(store.drawerHeight == TerminalSessionStore.defaultDrawerHeight)
        store.drawerHeight = 50
        #expect(store.drawerHeight == TerminalSessionStore.minimumDrawerHeight)
        store.drawerHeight = 400
        #expect(TerminalSessionStore(userDefaults: defaults).drawerHeight == 400)
    }

    @Test func launchHelpersBuildEnvironment() {
        #expect(TerminalLaunch.loginShellPath(environment: [:]) == "/bin/zsh")
        #expect(TerminalLaunch.loginShellPath(environment: ["SHELL": "/bin/bash"]) == "/bin/bash")
        let environment = TerminalLaunch.shellEnvironment(base: ["TERM": "dumb", "HOME": "/home"])
        #expect(environment.contains("TERM=xterm-256color"))
        #expect(environment.contains("COLORTERM=truecolor"))
        #expect(environment.contains("BETH=1"))
        #expect(environment.contains("SHELL=/bin/zsh"))
        #expect(environment.contains("HOME=/home"))
    }

    @Test func adjacentTabSelectionWrapsAround() {
        let store = makeStore()
        let first = store.openTab(TerminalTabRequest(workingDirectory: "/work/one"))
        let second = store.openTab(TerminalTabRequest(workingDirectory: "/work/two"))
        let third = store.openTab(TerminalTabRequest(workingDirectory: "/work/three"))
        store.selectAdjacentTab(offset: 1)
        #expect(store.selectedTabId == first)
        store.selectAdjacentTab(offset: -1)
        #expect(store.selectedTabId == third)
        store.selectAdjacentTab(offset: -1)
        #expect(store.selectedTabId == second)
    }

    @Test func adjacentTabSelectionDoesNothingWithOneTab() {
        let store = makeStore()
        let only = store.openTab(TerminalTabRequest(workingDirectory: "/work/one"))
        store.selectAdjacentTab(offset: 1)
        #expect(store.selectedTabId == only)
    }
}
