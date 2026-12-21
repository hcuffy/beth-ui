import Foundation

public struct UpdateChecker: Sendable {
    private let source: UpdateSource
    private let network: any UpdateNetwork

    public init(source: UpdateSource, network: any UpdateNetwork) {
        self.source = source
        self.network = network
    }

    public func newestRelease(on channel: UpdateChannel) async throws(UpdateError) -> UpdateRelease? {
        guard source.canCheck, let repository = source.repository, let current = source.currentVersion, let url = source.releasesUrl else {
            throw .notAvailable(source.unavailableReason ?? "Updates are not set up for this build.")
        }
        let data = try await network.fetch(url)
        let releases = try GitHubReleaseParser(repository: repository).parse(data)
        return Self.newest(in: releases, on: channel, above: current)
    }

    static func newest(in releases: [UpdateRelease], on channel: UpdateChannel, above current: AppVersion) -> UpdateRelease? {
        releases
            .filter { channel.includes($0) && $0.version > current }
            .max { $0.version < $1.version }
    }
}
