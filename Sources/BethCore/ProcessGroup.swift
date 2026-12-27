import Darwin

enum ProcessGroup {
    static func isAlive(_ identifier: pid_t) -> Bool {
        identifier > 0 && kill(-identifier, 0) == 0
    }

    static func signal(_ identifier: pid_t, _ signal: Int32) {
        guard identifier > 0 else { return }
        kill(-identifier, signal)
    }
}
