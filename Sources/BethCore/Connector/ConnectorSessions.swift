import Foundation
import Synchronization

public final class ConnectorSessions: Sendable {
    private let identifiers = Mutex<[String]>([])

    public init() {}

    func issue() throws(ConnectorTokenError) -> String {
        let identifier = try ConnectorRandom.base64Url(byteCount: 16)
        identifiers.withLock { list in
            list.append(identifier)
            if list.count > ConnectorLimits.maximumSessions { list.removeFirst(list.count - ConnectorLimits.maximumSessions) }
        }
        return identifier
    }

    func contains(_ identifier: String) -> Bool {
        identifiers.withLock { list in list.contains { ConnectorAuth.constantTimeEquals($0, identifier) } }
    }
}
