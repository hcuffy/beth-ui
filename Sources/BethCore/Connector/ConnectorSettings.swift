import Foundation
import Observation

@MainActor
@Observable
public final class ConnectorSettings {
    private static let enabledKey = "connectorEnabled"
    private static let portKey = "connectorPort"
    private static let publicUrlKey = "connectorPublicUrl"
    private static let toolOverridesKey = "connectorToolOverrides"
    private static let todayDetailKey = "connectorTodayDetail"

    @ObservationIgnored private let userDefaults: UserDefaults

    public var isEnabled: Bool {
        didSet { userDefaults.set(isEnabled, forKey: Self.enabledKey) }
    }

    public var port: Int {
        didSet { userDefaults.set(port, forKey: Self.portKey) }
    }

    public var publicUrl: String {
        didSet { userDefaults.set(publicUrl, forKey: Self.publicUrlKey) }
    }

    public var todayDetail: ConnectorDetail {
        didSet { userDefaults.set(todayDetail.rawValue, forKey: Self.todayDetailKey) }
    }

    public private(set) var toolOverrides: [String: Bool]

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        isEnabled = userDefaults.bool(forKey: Self.enabledKey)
        let storedPort = userDefaults.integer(forKey: Self.portKey)
        port = ConnectorLimits.portRange.contains(storedPort) ? storedPort : ConnectorLimits.defaultPort
        publicUrl = userDefaults.string(forKey: Self.publicUrlKey) ?? ""
        todayDetail = userDefaults.string(forKey: Self.todayDetailKey).flatMap(ConnectorDetail.init(rawValue:)) ?? .countsOnly
        toolOverrides = userDefaults.dictionary(forKey: Self.toolOverridesKey) as? [String: Bool] ?? [:]
    }

    public static func portMessage(_ text: String) -> String? {
        guard let value = Int(text.trimmingCharacters(in: .whitespaces)), ConnectorLimits.portRange.contains(value) else {
            return "Use a port from \(ConnectorLimits.portRange.lowerBound) to \(ConnectorLimits.portRange.upperBound)."
        }
        return nil
    }

    public func isToolEnabled(_ tool: ConnectorTool) -> Bool {
        toolOverrides[tool.name] ?? tool.isEnabledByDefault
    }

    public func setTool(_ tool: ConnectorTool, isEnabled: Bool) {
        toolOverrides[tool.name] = isEnabled
        userDefaults.set(toolOverrides, forKey: Self.toolOverridesKey)
    }

    public var runtimeConfig: ConnectorRuntimeConfig {
        ConnectorRuntimeConfig(
            enabledTools: Set(ConnectorTools.all.filter(isToolEnabled).map(\.name)),
            todayDetail: todayDetail,
            allowedOrigins: Set([ConnectorEndpoint.origin(for: publicUrl)].compactMap { $0 }))
    }
}
