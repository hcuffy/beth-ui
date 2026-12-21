import Foundation
import Testing

@testable import BethCore

struct UpdateCheckerTests {
    private let listing = UpdateFixtures.listing([
        UpdateFixtures.release(tag: "v0.1.0"), UpdateFixtures.release(tag: "v0.2.0"),
        UpdateFixtures.release(tag: "v0.3.0-beta.2", prerelease: true), UpdateFixtures.release(tag: "v0.3.0-beta.10", prerelease: true),
    ])

    private func checker(version: String) -> UpdateChecker {
        let network = FakeUpdateNetwork(listing: listing, signature: Data(), image: Data())
        return UpdateChecker(source: UpdateFixtures.source(version: version), network: network)
    }

    @Test func stableChannelIgnoresPrereleases() async throws {
        let release = try await checker(version: "0.1.0").newestRelease(on: .stable)
        #expect(release?.tag == "v0.2.0")
    }

    @Test func betaChannelTakesTheNewestOfAllReleases() async throws {
        let release = try await checker(version: "0.1.0").newestRelease(on: .beta)
        #expect(release?.tag == "v0.3.0-beta.10")
    }

    @Test func nothingIsOfferedWhenCurrent() async throws {
        #expect(try await checker(version: "0.2.0").newestRelease(on: .stable) == nil)
        #expect(try await checker(version: "0.3.0-beta.10").newestRelease(on: .beta) == nil)
    }

    @Test func aBetaBuildMovesToTheStableReleaseOfTheSameNumber() async throws {
        let network = FakeUpdateNetwork(listing: UpdateFixtures.listing([UpdateFixtures.release(tag: "v0.1.0")]), signature: Data(), image: Data())
        let checker = UpdateChecker(source: UpdateFixtures.source(version: "0.1.0-beta.5"), network: network)
        #expect(try await checker.newestRelease(on: .stable)?.tag == "v0.1.0")
    }

    @Test func neverOffersADowngradeWhenSwitchingToStable() async throws {
        let release = try await checker(version: "0.3.0-beta.2").newestRelease(on: .stable)
        #expect(release == nil)
    }

    @Test func developmentBuildsCannotCheck() async {
        let source = UpdateFixtures.source(bundleUrl: URL(fileURLWithPath: "/work/.build/debug"))
        let checker = UpdateChecker(source: source, network: FakeUpdateNetwork(listing: listing, signature: Data(), image: Data()))
        await #expect(throws: UpdateError.self) { try await checker.newestRelease(on: .stable) }
    }
}

struct UpdateSourceVersionTests {
    @Test func theReleaseLabelWinsOverTheBundleVersion() {
        let info: [String: Any] = ["CFBundleShortVersionString": "0.1.0", "BethReleaseLabel": "0.1.0-beta.5"]
        #expect(UpdateSource.version(in: info)?.description == "0.1.0-beta.5")
    }

    @Test func theBundleVersionIsUsedWithoutALabel() {
        #expect(UpdateSource.version(in: ["CFBundleShortVersionString": "0.1.0"])?.description == "0.1.0")
        #expect(UpdateSource.version(in: ["CFBundleShortVersionString": "0.1.0", "BethReleaseLabel": "garbage"])?.description == "0.1.0")
        #expect(UpdateSource.version(in: [:]) == nil)
    }

    @Test func repositoryNamesAreValidated() {
        for text in ["owner", "owner/repo/extra", "../repo", "owner/..", "owner/re po", ""] {
            let source = UpdateSource(
                repository: text, publicKey: nil, currentVersion: nil, bundleIdentifier: nil, bundleUrl: URL(fileURLWithPath: "/a/B.app"))
            #expect(source.repository == nil, "\(text)")
        }
        let valid = UpdateSource(
            repository: "owner/repo.name-1", publicKey: nil, currentVersion: nil, bundleIdentifier: nil, bundleUrl: URL(fileURLWithPath: "/a/B.app"))
        #expect(valid.repository == "owner/repo.name-1")
    }
}
