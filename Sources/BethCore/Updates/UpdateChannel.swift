import Foundation

public enum UpdateChannel: String, Sendable, CaseIterable, Identifiable {
    case stable
    case beta

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .stable: "Stable"
        case .beta: "Beta"
        }
    }

    public var summary: String {
        switch self {
        case .stable: "Tested releases only."
        case .beta: "Early builds with new features, which may have bugs. Stable releases are included."
        }
    }

    public func includes(_ release: UpdateRelease) -> Bool {
        switch self {
        case .stable: !release.isPrerelease
        case .beta: true
        }
    }
}
