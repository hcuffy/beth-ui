import Foundation

public struct ManualLocation: Equatable, Sendable {
    public static let onlineAddress = "https://github.com/hcuffy/beth-ui/blob/main/docs/MANUAL.md"

    public let bundled: URL?
    public let online: URL

    public init(bundled: URL?) {
        self.bundled = bundled
        online = URL(string: Self.onlineAddress) ?? URL(filePath: "/")
    }

    public func open(using opener: (URL) -> Bool) {
        if let bundled, opener(bundled) { return }
        _ = opener(online)
    }
}
