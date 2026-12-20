import Foundation
import Synchronization

final class SlackUserCache: Sendable {
    private let names = Mutex<[String: String]>([:])
    private let externalVerdicts = Mutex<[String: Bool]>([:])
    private let ownTeam = Mutex<String?>(nil)

    var ownTeamId: String? {
        get { ownTeam.withLock { $0 } }
        set { ownTeam.withLock { $0 = newValue } }
    }

    func externalVerdict(for id: String) -> Bool? {
        externalVerdicts.withLock { $0[id] }
    }

    func storeExternalVerdict(_ isExternal: Bool, for id: String) {
        externalVerdicts.withLock { $0[id] = isExternal }
    }

    func name(for id: String) -> String? {
        names.withLock { $0[id] }
    }

    func store(_ name: String, for id: String) {
        names.withLock { $0[id] = name }
    }

    func known(_ ids: [String]) -> [String: String] {
        names.withLock { cache in
            var result: [String: String] = [:]
            for id in ids { result[id] = cache[id] }
            return result
        }
    }
}
