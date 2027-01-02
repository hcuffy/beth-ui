import Foundation
import Testing

@testable import BethCore

@MainActor
struct UpdateStoreTests {
    @Test func aManualCheckFindsTheStableRelease() async throws {
        let harness = try UpdateStoreHarness.make()
        defer { harness.cleanUp() }
        var found: [String] = []
        harness.store.onReleaseFound = { found.append($0.tag) }
        await harness.store.checkForUpdates(isManual: true)
        #expect(harness.store.state.release?.tag == "v0.2.0")
        #expect(harness.settings.lastCheckDate != nil)
        #expect(found.isEmpty)
    }

    @Test func theBetaChannelFindsTheBetaRelease() async throws {
        let harness = try UpdateStoreHarness.make()
        defer { harness.cleanUp() }
        harness.settings.channel = .beta
        await harness.store.checkForUpdates(isManual: true)
        #expect(harness.store.state.release?.tag == "v0.3.0-beta.1")
    }

    @Test func anAutomaticCheckTellsOnceAboutEachRelease() async throws {
        let harness = try UpdateStoreHarness.make()
        defer { harness.cleanUp() }
        var found: [String] = []
        harness.store.onReleaseFound = { found.append($0.tag) }
        await harness.store.checkForUpdates(isManual: false)
        await harness.store.checkForUpdates(isManual: false)
        #expect(found == ["v0.2.0"])
    }

    @Test func aSkippedReleaseStaysQuietExceptForAManualCheck() async throws {
        let harness = try UpdateStoreHarness.make()
        defer { harness.cleanUp() }
        await harness.store.checkForUpdates(isManual: true)
        harness.store.skipRelease()
        #expect(harness.settings.skippedVersion == "v0.2.0")
        await harness.store.checkForUpdates(isManual: false)
        #expect(harness.store.state == .upToDate)
        await harness.store.checkForUpdates(isManual: true)
        #expect(harness.store.state.release?.tag == "v0.2.0")
    }

    @Test func dismissingHidesTheBannerUntilTheNextManualCheck() async throws {
        let harness = try UpdateStoreHarness.make()
        defer { harness.cleanUp() }
        await harness.store.checkForUpdates(isManual: true)
        #expect(harness.store.visibleRelease != nil)
        harness.store.dismissBanner()
        #expect(harness.store.visibleRelease == nil)
        await harness.store.checkForUpdates(isManual: true)
        #expect(harness.store.visibleRelease != nil)
    }

    @Test func updateNowVerifiesStagesAndReplacesTheApp() async throws {
        let harness = try UpdateStoreHarness.make()
        defer { harness.cleanUp() }
        await harness.store.checkForUpdates(isManual: true)
        let installed = await harness.store.updateNow()
        #expect(installed)
        #expect(harness.installedMarker == "new")
        let backup = harness.root.appendingPathComponent("updates/previous/Beth.app/marker.txt")
        #expect(FileManager.default.fileExists(atPath: backup.path))
    }

    @Test func aWrongSignatureStopsBeforeAnythingIsUnpacked() async throws {
        var options = UpdateStoreHarness.Options()
        options.signsCorrectly = false
        let harness = try UpdateStoreHarness.make(options)
        defer { harness.cleanUp() }
        await harness.store.checkForUpdates(isManual: true)
        let installed = await harness.store.updateNow()
        #expect(!installed)
        #expect(harness.installedMarker == "old")
        guard case .failed(let message, let release) = harness.store.state else {
            Issue.record("expected failure, got \(harness.store.state)")
            return
        }
        #expect(message == UpdateError.signatureInvalid.message)
        #expect(release?.tag == "v0.2.0")
    }

    @Test func aFailedCodeSignatureCheckStopsTheInstall() async throws {
        var options = UpdateStoreHarness.Options()
        options.codesignSucceeds = false
        let harness = try UpdateStoreHarness.make(options)
        defer { harness.cleanUp() }
        await harness.store.checkForUpdates(isManual: true)
        #expect(await harness.store.updateNow() == false)
        #expect(harness.installedMarker == "old")
    }

    @Test func anImageWithAnotherBundleIdentifierIsRefused() async throws {
        var options = UpdateStoreHarness.Options()
        options.bundleIdentifierInImage = "example.other"
        let harness = try UpdateStoreHarness.make(options)
        defer { harness.cleanUp() }
        await harness.store.checkForUpdates(isManual: true)
        #expect(await harness.store.updateNow() == false)
        #expect(harness.installedMarker == "old")
    }

    @Test func aBuildWithoutAPublicKeyCannotInstall() async throws {
        var options = UpdateStoreHarness.Options()
        options.hasPublicKey = false
        let harness = try UpdateStoreHarness.make(options)
        defer { harness.cleanUp() }
        await harness.store.checkForUpdates(isManual: true)
        #expect(harness.store.state.release != nil)
        #expect(await harness.store.updateNow() == false)
        #expect(harness.installedMarker == "old")
        #expect(harness.network.log.urls.allSatisfy { !$0.lastPathComponent.hasSuffix(".dmg") })
    }

    @Test func automaticInstallStagesInTheBackgroundAndInstallsOnQuit() async throws {
        let harness = try UpdateStoreHarness.make()
        defer { harness.cleanUp() }
        await harness.store.checkForUpdates(isManual: false)
        guard case .ready = harness.store.state else {
            Issue.record("expected ready, got \(harness.store.state)")
            return
        }
        #expect(harness.installedMarker == "old")
        harness.store.installPendingUpdateOnQuit()
        #expect(harness.installedMarker == "new")
    }

    @Test func quitDoesNotInstallWhenAutomaticInstallIsTurnedOff() async throws {
        let harness = try UpdateStoreHarness.make()
        defer { harness.cleanUp() }
        harness.settings.installsAutomatically = false
        await harness.store.checkForUpdates(isManual: false)
        harness.store.installPendingUpdateOnQuit()
        #expect(harness.installedMarker == "old")
    }

    @Test func aBuildWithoutAPublicKeyDoesNotInstallByDefault() async throws {
        var options = UpdateStoreHarness.Options()
        options.hasPublicKey = false
        let harness = try UpdateStoreHarness.make(options)
        defer { harness.cleanUp() }
        await harness.store.checkForUpdates(isManual: false)
        harness.store.installPendingUpdateOnQuit()
        #expect(harness.settings.installsAutomatically)
        #expect(harness.installedMarker == "old")
        #expect(harness.network.log.urls.allSatisfy { !$0.lastPathComponent.hasSuffix(".dmg") })
    }

    @Test func switchingToStableDropsAStagedBeta() async throws {
        var options = UpdateStoreHarness.Options()
        options.channel = .beta
        options.imageVersion = "0.3.0-beta.1"
        let harness = try UpdateStoreHarness.make(options)
        defer { harness.cleanUp() }
        harness.settings.installsAutomatically = true
        await harness.store.checkForUpdates(isManual: false)
        guard case .ready(let staged) = harness.store.state else {
            Issue.record("expected ready, got \(harness.store.state)")
            return
        }
        #expect(staged.tag == "v0.3.0-beta.1")
        harness.settings.channel = .stable
        harness.store.installPendingUpdateOnQuit()
        #expect(harness.installedMarker == "old")
        await harness.store.channelChanged()
        #expect(harness.store.state.release?.tag == "v0.2.0")
    }

    @Test func aFailedAutomaticCheckKeepsAPendingUpdate() async throws {
        let harness = try UpdateStoreHarness.make()
        defer { harness.cleanUp() }
        await harness.store.checkForUpdates(isManual: true)
        let failing = FakeUpdateNetwork(listing: Data(), signature: Data(), image: Data(), listingFails: true)
        let store = UpdateStore(
            settings: harness.settings,
            dependencies: UpdateDependencies(
                source: harness.store.source, network: failing, runner: FakeCommandRunner { _ in CommandResult(standardOutput: "") },
                workDirectory: harness.root.appendingPathComponent("updates")))
        await store.checkForUpdates(isManual: true)
        #expect(store.state.release == nil)
        await harness.store.checkForUpdates(isManual: false)
        #expect(harness.store.state.release?.tag == "v0.2.0")
    }

    @Test func theRunningBackupCopyCannotUpdateItself() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("beth-backup-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let backup = root.appendingPathComponent("previous", isDirectory: true)
        let running = backup.appendingPathComponent("Beth.app", isDirectory: true)
        try FileManager.default.createDirectory(at: running, withIntermediateDirectories: true)
        #expect(throws: UpdateError.self) { try UpdateInstaller.preflight(target: running, backupDirectory: backup) }
    }
}
