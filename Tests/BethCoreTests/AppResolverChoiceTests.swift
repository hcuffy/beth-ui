import Foundation
import Testing

@testable import BethCore

struct FakeInstalledApps: InstalledAppsProvider {
    var installed: [String: String] = [:]
    var existingPaths: Set<String> = []

    func applicationURL(bundleIdentifier: String) -> URL? {
        installed[bundleIdentifier].map { URL(fileURLWithPath: $0) }
    }

    func applicationExists(atPath path: String) -> Bool {
        existingPaths.contains(path)
    }
}

struct AppResolverChoiceTests {
    private let candidates = [
        KnownApp(name: "First", bundleIdentifier: "example.first"),
        KnownApp(name: "Second", bundleIdentifier: "example.second"),
    ]

    @Test func autoPicksFirstInstalledInListOrder() {
        let provider = FakeInstalledApps(installed: ["example.second": "/Applications/Second.app", "example.first": "/Applications/First.app"])
        #expect(AppResolver.resolve(.auto, from: candidates, using: provider)?.name == "First")
        let onlySecond = FakeInstalledApps(installed: ["example.second": "/Applications/Second.app"])
        #expect(AppResolver.resolve(.auto, from: candidates, using: onlySecond)?.name == "Second")
    }

    @Test func autoIsNilWhenNothingInstalled() {
        #expect(AppResolver.resolve(.auto, from: candidates, using: FakeInstalledApps()) == nil)
    }

    @Test func knownChoiceWinsWhenInstalled() {
        let provider = FakeInstalledApps(installed: ["example.second": "/Applications/Second.app", "example.first": "/Applications/First.app"])
        #expect(AppResolver.resolve(.known("example.second"), from: candidates, using: provider)?.name == "Second")
    }

    @Test func missingKnownChoiceFallsBackToAuto() {
        let provider = FakeInstalledApps(installed: ["example.first": "/Applications/First.app"])
        #expect(AppResolver.resolve(.known("example.second"), from: candidates, using: provider)?.name == "First")
    }

    @Test func customChoiceUsesFolderNameWithoutSuffix() {
        let provider = FakeInstalledApps(existingPaths: ["/Users/example/Apps/My Editor.app"])
        let app = AppResolver.resolve(.custom("/Users/example/Apps/My Editor.app"), from: candidates, using: provider)
        #expect(app?.name == "My Editor")
        #expect(app?.url.path == "/Users/example/Apps/My Editor.app")
    }

    @Test func missingCustomChoiceFallsBackToAuto() {
        let provider = FakeInstalledApps(installed: ["example.first": "/Applications/First.app"])
        #expect(AppResolver.resolve(.custom("/Users/example/Gone.app"), from: candidates, using: provider)?.name == "First")
    }

    @Test func storageValueRoundTrips() {
        for choice in [AppChoice.auto, .known("example.first"), .custom("/Users/example/Apps/Tool.app")] {
            #expect(AppChoice(storageValue: choice.storageValue) == choice)
        }
        #expect(AppChoice(storageValue: "garbage") == .auto)
        #expect(AppChoice(storageValue: "bundle:") == .auto)
    }

    @Test func knownListsHaveUniqueBundleIdentifiers() {
        for list in [KnownApps.terminals, KnownApps.editors] {
            #expect(Set(list.map(\.bundleIdentifier)).count == list.count)
        }
    }
}
