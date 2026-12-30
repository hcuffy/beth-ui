import BethCore
import Foundation
import Testing

@MainActor
struct TerminalMenuFindingsTests {
    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "terminal-menu-findings-\(UUID().uuidString)"))
    }

    private func open(_ directory: String, in store: TerminalSessionStore) -> UUID {
        store.openTab(TerminalTabRequest(workingDirectory: directory))
    }

    @Test func drawerIsClosedAfterRelaunch() throws {
        let defaults = try makeDefaults()
        defaults.set(true, forKey: "terminalDrawerVisible")
        _ = open("/Users/example/app", in: TerminalSessionStore(userDefaults: defaults))
        let relaunched = TerminalSessionStore(userDefaults: defaults)
        #expect(relaunched.tabs.isEmpty)
        #expect(!relaunched.isDrawerVisible)
    }

    @Test func busyTabStaysOpenWhenTheCloseIsDeclined() throws {
        let store = TerminalSessionStore(userDefaults: try makeDefaults())
        let tab = open("/Users/example/app", in: store)
        var asked = 0
        store.isTabBusy = { _ in true }
        store.confirmEndingPrograms = { _ in
            asked += 1
            return false
        }
        store.requestCloseSelectedTab()
        #expect(store.tabs.map(\.id) == [tab])
        store.confirmEndingPrograms = { _ in true }
        store.requestCloseTab(id: tab)
        #expect(store.tabs.isEmpty)
        #expect(asked == 1)
    }

    @Test func idleTabClosesWithoutAsking() throws {
        let store = TerminalSessionStore(userDefaults: try makeDefaults())
        let tab = open("/Users/example/app", in: store)
        store.confirmEndingPrograms = { _ in false }
        store.requestCloseTab(id: tab)
        #expect(store.tabs.isEmpty)
    }

    @Test func quitAsksOnceForAllBusyTabs() throws {
        let store = TerminalSessionStore(userDefaults: try makeDefaults())
        let first = open("/Users/example/one", in: store)
        _ = open("/Users/example/two", in: store)
        let third = open("/Users/example/three", in: store)
        var questions: [[UUID]] = []
        store.confirmEndingPrograms = { tabs in
            questions.append(tabs.map(\.id))
            return false
        }
        #expect(store.confirmQuit())
        store.isTabBusy = { [first, third] in $0 == first || $0 == third }
        #expect(!store.confirmQuit())
        #expect(questions == [[first, third]])
    }

    @Test func onlyAnotherForegroundGroupCountsAsARunningProgram() {
        #expect(TerminalForeground(shellProcessId: 100, foregroundGroupId: 200).isRunningProgram)
        #expect(!TerminalForeground(shellProcessId: 100, foregroundGroupId: 100).isRunningProgram)
        #expect(!TerminalForeground(shellProcessId: 100, terminalDescriptor: -1).isRunningProgram)
        #expect(!TerminalForeground(shellProcessId: 0, foregroundGroupId: 200).isRunningProgram)
    }

    @Test func voiceCardNamesARunningProgram() throws {
        let store = TerminalSessionStore(userDefaults: try makeDefaults())
        _ = open("/Users/example/app", in: store)
        store.isTabBusy = { _ in true }
        #expect(VoiceTabClose(store: store)?.effect == "Close terminal tab \"app\". A program is still running in it and will be ended.")
    }

    @Test func tooltipHoldsTheFullTitleAndFolder() {
        let tab = TerminalTab(workingDirectory: "/Users/example/Projects-alpha-service")
        #expect(tab.tooltip == "Projects-alpha-service\n/Users/example/Projects-alpha-service")
    }

    @Test func closeTabIsListedOnlyWithOpenTabs() {
        let closeTab = PaletteItem(id: "action:close-tab", title: "Close terminal tab", group: .action)
        let newTab = PaletteItem(id: "action:new-tab", title: "New terminal tab", group: .action)
        #expect(!closeTab.isListed(hasTerminalTabs: false))
        #expect(closeTab.isListed(hasTerminalTabs: true))
        #expect(newTab.isListed(hasTerminalTabs: false))
    }

    @Test func manualLocationKeepsTheBundledCopyAndAnOnlineFallback() {
        let bundled = URL(filePath: "/Applications/Beth.app/Contents/Resources/MANUAL.md")
        let manual = ManualLocation(bundled: bundled)
        #expect(manual.bundled == bundled)
        #expect(manual.online.absoluteString == ManualLocation.onlineAddress)
    }
}
