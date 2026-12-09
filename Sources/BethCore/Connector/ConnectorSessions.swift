import Foundation
import Synchronization

public final class ConnectorSessions: Sendable {
    private struct Entry {
        let identifier: String
        let clientName: String?
    }

    private let entries = Mutex<[Entry]>([])

    public init() {}

    func issue(clientName: String? = nil) throws(ConnectorTokenError) -> String {
        let identifier = try ConnectorRandom.base64Url(byteCount: 16)
        let cleaned = clientName.flatMap(LocalTaskOrigin.cleanedClientName)
        entries.withLock { list in
            list.append(Entry(identifier: identifier, clientName: cleaned))
            if list.count > ConnectorLimits.maximumSessions { list.removeFirst(list.count - ConnectorLimits.maximumSessions) }
        }
        return identifier
    }

    func contains(_ identifier: String) -> Bool {
        entries.withLock { list in list.contains { ConnectorAuth.constantTimeEquals($0.identifier, identifier) } }
    }

    func clientName(for identifier: String) -> String? {
        entries.withLock { list in list.first { ConnectorAuth.constantTimeEquals($0.identifier, identifier) }?.clientName }
    }
}
