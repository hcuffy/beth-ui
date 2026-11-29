import CoreServices
import Foundation
import Synchronization

final class PathChangeBox: Sendable {
    let handler: @Sendable () -> Void

    init(handler: @escaping @Sendable () -> Void) {
        self.handler = handler
    }
}

public final class PathChangeWatcher: Sendable {
    private struct State {
        var stream: FSEventStreamRef?
        var paths: [String] = []
    }

    private let latency: TimeInterval
    private let box: PathChangeBox
    private let queue = DispatchQueue(label: "io.github.hcuffy.beth.path-change-watcher", qos: .utility)
    private let state = Mutex(State())

    public init(latency: TimeInterval = 0.3, handler: @escaping @Sendable () -> Void) {
        self.latency = latency
        self.box = PathChangeBox(handler: handler)
    }

    deinit {
        stop()
    }

    public var watchedPaths: [String] { state.withLock { $0.paths } }

    public func update(paths: [String]) {
        let wanted = Array(Set(paths)).sorted()
        state.withLock { state in
            guard state.paths != wanted else { return }
            close(&state)
            guard !wanted.isEmpty else { return }
            open(&state, paths: wanted)
        }
    }

    public func stop() {
        state.withLock { close(&$0) }
    }

    private func open(_ state: inout State, paths: [String]) {
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(box).toOpaque(),
            retain: { info in
                guard let info else { return nil }
                _ = Unmanaged<PathChangeBox>.fromOpaque(info).retain()
                return UnsafeRawPointer(info)
            },
            release: { info in
                guard let info else { return }
                Unmanaged<PathChangeBox>.fromOpaque(info).release()
            },
            copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            Unmanaged<PathChangeBox>.fromOpaque(info).takeUnretainedValue().handler()
        }
        let flags = UInt32(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer)
        guard
            let created = FSEventStreamCreate(
                nil, callback, &context, paths as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency, flags)
        else { return }
        FSEventStreamSetDispatchQueue(created, queue)
        FSEventStreamStart(created)
        state.stream = created
        state.paths = paths
    }

    private func close(_ state: inout State) {
        guard let running = state.stream else { return }
        FSEventStreamStop(running)
        FSEventStreamInvalidate(running)
        queue.sync {}
        FSEventStreamRelease(running)
        state.stream = nil
        state.paths = []
    }
}
