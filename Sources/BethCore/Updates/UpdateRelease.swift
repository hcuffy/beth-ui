import Foundation

public struct UpdateAsset: Sendable, Equatable {
    public let name: String
    public let url: URL
    public let size: Int
}

public struct UpdateRelease: Sendable, Equatable, Identifiable {
    public let version: AppVersion
    public let tag: String
    public let isPrerelease: Bool
    public let pageUrl: URL
    public let notes: String
    public let publishedAt: Date?
    public let diskImage: UpdateAsset?
    public let signature: UpdateAsset?

    public var id: String { tag }

    public var isInstallable: Bool { diskImage != nil && signature != nil }
}
