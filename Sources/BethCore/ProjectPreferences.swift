import Foundation
import Observation

@MainActor
@Observable
public final class ProjectPreferences {
    public nonisolated static let scanDepthRange = 1...3
    public nonisolated static let defaultScanDepth = 1

    private static let scanDepthKey = "projectScanDepth"

    @ObservationIgnored private let userDefaults: UserDefaults

    public var scanDepth: Int {
        didSet {
            let clamped = Self.clamped(scanDepth)
            guard clamped == scanDepth else {
                scanDepth = clamped
                return
            }
            userDefaults.set(scanDepth, forKey: Self.scanDepthKey)
        }
    }

    public init(userDefaults: UserDefaults) {
        self.userDefaults = userDefaults
        let stored = userDefaults.object(forKey: Self.scanDepthKey) as? Int
        scanDepth = Self.clamped(stored ?? Self.defaultScanDepth)
    }

    public nonisolated static func clamped(_ depth: Int) -> Int {
        min(max(depth, scanDepthRange.lowerBound), scanDepthRange.upperBound)
    }
}
