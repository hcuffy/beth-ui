import BethCore
import Darwin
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
        store.confirmEndingPrograms = { _, _ in
            asked += 1
            return false
        }
        store.requestCloseSelectedTab()
        #expect(store.tabs.map(\.id) == [tab])
        store.confirmEndingPrograms = { _, _ in true }
        store.requestCloseTab(id: tab)
        #expect(store.tabs.isEmpty)
        #expect(asked == 1)
    }

    @Test func idleTabClosesWithoutAsking() throws {
        let store = TerminalSessionStore(userDefaults: try makeDefaults())
        let tab = open("/Users/example/app", in: store)
        store.confirmEndingPrograms = { _, _ in false }
        store.requestCloseTab(id: tab)
        #expect(store.tabs.isEmpty)
    }

    @Test func quitAsksOnceForAllBusyTabs() throws {
        let store = TerminalSessionStore(userDefaults: try makeDefaults())
        let first = open("/Users/example/one", in: store)
        _ = open("/Users/example/two", in: store)
        let third = open("/Users/example/three", in: store)
        var questions: [[UUID]] = []
        var endings: [TerminalEnding] = []
        store.confirmEndingPrograms = { tabs, ending in
            questions.append(tabs.map(\.id))
            endings.append(ending)
            return false
        }
        #expect(store.confirmQuit())
        store.isTabBusy = { [first, third] in $0 == first || $0 == third }
        #expect(!store.confirmQuit())
        #expect(questions == [[first, third]])
        #expect(endings == [.quitting])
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

    @Test func helpOpensTheBundledManualAndFallsBackOnline() {
        let bundled = URL(filePath: "/Applications/Beth.app/Contents/Resources/MANUAL.md")
        let manual = ManualLocation(bundled: bundled)
        var opened: [URL] = []
        manual.open { url in
            opened.append(url)
            return true
        }
        #expect(opened == [bundled])
        opened = []
        manual.open { url in
            opened.append(url)
            return false
        }
        #expect(opened == [bundled, manual.online])
    }

    @Test func aProgramInARealTerminalCountsAsRunning() async throws {
        var primary: Int32 = -1
        let program = strdup("/bin/sh")
        let interactive = strdup("-i")
        defer {
            free(program)
            free(interactive)
        }
        var arguments: [UnsafeMutablePointer<CChar>?] = [program, interactive, nil]
        let shell = forkpty(&primary, nil, nil, nil)
        if shell == 0 {
            execv("/bin/sh", &arguments)
            _exit(127)
        }
        try #require(shell > 0)
        defer {
            kill(shell, SIGKILL)
            close(primary)
            waitpid(shell, nil, 0)
        }
        let isRunning = { TerminalForeground(shellProcessId: shell, terminalDescriptor: primary).isRunningProgram }
        #expect(fcntl(primary, F_SETFL, O_NONBLOCK) == 0)
        let drain = {
            var buffer = [UInt8](repeating: 0, count: 1024)
            while read(primary, &buffer, buffer.count) > 0 {}
        }
        #expect(
            await waitUntil(timeout: .seconds(30)) {
                drain()
                return tcgetpgrp(primary) == shell
            })
        #expect(!isRunning())
        let command = "/bin/sleep 60\n"
        #expect(write(primary, command, command.utf8.count) == command.utf8.count)
        #expect(
            await waitUntil(timeout: .seconds(30)) {
                drain()
                return isRunning()
            })
    }
}
