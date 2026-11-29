import Foundation
import Synchronization

final class SlackUserCache: Sendable {
    private let names = Mutex<[String: String]>([:])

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
