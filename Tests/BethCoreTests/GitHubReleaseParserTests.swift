import Foundation
import Testing

@testable import BethCore

struct GitHubReleaseParserTests {
    private let parser = GitHubReleaseParser(repository: UpdateFixtures.repository)

    @Test func readsReleasesWithTheirAssets() throws {
        let data = UpdateFixtures.listing([UpdateFixtures.release(tag: "v0.2.0"), UpdateFixtures.release(tag: "v0.3.0-beta.1", prerelease: true)])
        let releases = try parser.parse(data)
        #expect(releases.map(\.tag) == ["v0.2.0", "v0.3.0-beta.1"])
        #expect(releases[0].isInstallable)
        #expect(releases[0].diskImage?.name == "Beth-0.2.0.dmg")
        #expect(releases[0].signature?.name == "Beth-0.2.0.dmg.sig")
        #expect(releases[1].isPrerelease)
        #expect(releases[0].notes == "Notes for v0.2.0")
        #expect(releases[0].publishedAt != nil)
    }

    @Test func skipsDraftsAndTagsThatAreNotVersions() throws {
        let data = UpdateFixtures.listing([
            UpdateFixtures.release(tag: "v0.2.0", draft: true), UpdateFixtures.release(tag: "nightly"), UpdateFixtures.release(tag: "v0.4"),
        ])
        #expect(try parser.parse(data).isEmpty)
    }

    @Test func releaseWithoutSignatureIsNotInstallable() throws {
        let data = UpdateFixtures.listing([UpdateFixtures.release(tag: "v0.2.0", withSignature: false)])
        let release = try #require(try parser.parse(data).first)
        #expect(release.diskImage != nil)
        #expect(!release.isInstallable)
    }

    @Test func ignoresAssetsFromOtherHostsOrPaths() throws {
        let foreign = UpdateFixtures.release(tag: "v0.2.0").replacingOccurrences(
            of: "https://github.com/example/beth/releases/download", with: "https://example.com/example/beth/releases/download")
        let otherRepository = UpdateFixtures.release(tag: "v0.2.0").replacingOccurrences(
            of: "/example/beth/releases/download", with: "/other/beth/releases/download")
        let foreignRelease = try #require(try parser.parse(UpdateFixtures.listing([foreign])).first)
        let otherRelease = try #require(try parser.parse(UpdateFixtures.listing([otherRepository])).first)
        #expect(foreignRelease.diskImage == nil)
        #expect(otherRelease.diskImage == nil)
    }

    @Test func ignoresAssetNamedForAnotherVersion() throws {
        let data = UpdateFixtures.listing([UpdateFixtures.release(tag: "v0.2.0").replacingOccurrences(of: "Beth-0.2.0.dmg", with: "Beth-9.9.9.dmg")])
        let release = try #require(try parser.parse(data).first)
        #expect(release.diskImage == nil)
    }

    @Test func rejectsPageLinksOutsideTheRepository() throws {
        let data = UpdateFixtures.listing([
            UpdateFixtures.release(tag: "v0.2.0").replacingOccurrences(
                of: "github.com/example/beth/releases/tag", with: "github.com/other/beth/releases/tag")
        ])
        #expect(try parser.parse(data).isEmpty)
    }

    @Test func badJsonThrows() {
        #expect(throws: UpdateError.self) { try parser.parse(Data("{}".utf8)) }
    }
}
