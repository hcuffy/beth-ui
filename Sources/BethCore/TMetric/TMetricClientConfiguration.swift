import Foundation

extension McpClientConfiguration {
    public static let pollingIdleMultiplier = 3

    public static func polling(every interval: Duration, clientVersion: String) -> McpClientConfiguration {
        var configuration = McpClientConfiguration()
        configuration.clientVersion = clientVersion
        configuration.idleTimeout = max(configuration.idleTimeout, interval * Self.pollingIdleMultiplier)
        return configuration
    }
}
