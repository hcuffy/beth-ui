import Foundation
import Testing

@testable import BethCore

@MainActor
struct VoiceTabCloseTests {
    private func makeStore() throws -> TerminalSessionStore {
        let defaults = try #require(UserDefaults(suiteName: "voice-tab-close-\(UUID().uuidString)"))
        return TerminalSessionStore(userDefaults: defaults)
    }

    private func open(_ directory: String, in store: TerminalSessionStore) -> UUID {
        store.openTab(TerminalTabRequest(workingDirectory: directory))
    }

    @Test func theEffectNamesTheTab() throws {
        let store = try makeStore()
        _ = open("/Users/example/app", in: store)
        #expect(VoiceTabClose(store: store)?.effect == "Close terminal tab \"app\".")
    }

    @Test func closesTheNamedTab() throws {
        let store = try makeStore()
        let first = open("/Users/example/one", in: store)
        _ = open("/Users/example/two", in: store)
        let target = try #require(VoiceTabClose(store: store))
        #expect(target.close(in: store) == nil)
        #expect(store.tabs.map(\.id) == [first])
    }

    @Test func refusesWhenAnotherTabIsSelected() throws {
        let store = try makeStore()
        let first = open("/Users/example/one", in: store)
        _ = open("/Users/example/two", in: store)
        let target = try #require(VoiceTabClose(store: store))
        store.selectedTabId = first
        #expect(target.close(in: store) != nil)
        #expect(store.tabs.count == 2)
    }

    @Test func refusesWhenTheTabIsGone() throws {
        let store = try makeStore()
        _ = open("/Users/example/one", in: store)
        let second = open("/Users/example/two", in: store)
        let target = try #require(VoiceTabClose(store: store))
        store.closeTab(id: second)
        #expect(target.close(in: store) != nil)
        #expect(store.tabs.count == 1)
    }

    @Test func noTabMeansNoTarget() throws {
        #expect(VoiceTabClose(store: try makeStore()) == nil)
    }

    @Test func drawerUndoRestoresThePriorState() throws {
        let store = try makeStore()
        let restore = store.drawerRestorer()
        store.toggleDrawer()
        store.toggleDrawer()
        restore()
        #expect(!store.isDrawerVisible)
    }
}
