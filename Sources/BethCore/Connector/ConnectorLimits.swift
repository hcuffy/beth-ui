import Foundation

public enum ConnectorLimits {
    public static let defaultPort = 47821
    public static let portRange = 1024...65535
    public static let maximumHeaderCount = 32
    public static let maximumHeaderBytes = 16 * 1024
    public static let maximumBodyBytes = 64 * 1024
    public static let maximumTargetLength = 2048
    public static let readTimeoutSeconds = 10
    public static let headerTimeoutSeconds = 3
    public static let maximumConnections = 8
    public static let maximumHeaderPhaseConnections = 6
    public static let requestsPerSecond = 10
    public static let requestsPerMinute = 60
    public static let unauthenticatedRequestsPerSecond = 5
    public static let unauthenticatedRequestsPerMinute = 30
    public static let addTaskTitleSchemaLimit = 100
    public static let addTaskNoteSchemaLimit = 150
    public static let addTaskTextLimit = 180
    public static let approvalTimeoutSeconds = 120
    public static let maximumSessions = 32
    public static let maximumLogEntries = 500
    public static let endpointPath = "/mcp"
    public static let loopbackAddress = "127.0.0.1"
}
