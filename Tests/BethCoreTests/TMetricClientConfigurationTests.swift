import Testing

@testable import BethCore

struct TMetricClientConfigurationTests {
    @Test func idleTimeoutOutlastsTheDefaultPollInterval() {
        let configuration = McpClientConfiguration.polling(every: TMetricStoreDependencies.defaultPollInterval, clientVersion: "9.9")
        #expect(configuration.idleTimeout == .seconds(180))
        #expect(configuration.idleTimeout > TMetricStoreDependencies.defaultPollInterval)
        #expect(configuration.clientVersion == "9.9")
    }

    @Test func idleTimeoutGrowsWithLongerPollIntervals() {
        let configuration = McpClientConfiguration.polling(every: .seconds(120), clientVersion: "1.0")
        #expect(configuration.idleTimeout == .seconds(360))
    }

    @Test func idleTimeoutNeverDropsBelowTheDefault() {
        let configuration = McpClientConfiguration.polling(every: .seconds(5), clientVersion: "1.0")
        #expect(configuration.idleTimeout == McpClientConfiguration().idleTimeout)
    }
}
