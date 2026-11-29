import CoreServices
import Foundation
import Synchronization

final class WatcherCallbackBox: Sendable {
    private let matcher: GitChangeMatcher
    private let handler: @Sendable (Set<String>) -> Void

    init(matcher: GitChangeMatcher, handler: @escaping @Sendable (Set<String>) -> Void) {
        self.matcher = matcher
        self.handler = handler
    }

    func deliver(_ paths: [String]) {
        let affected = matcher.affectedRepositoryPaths(in: paths)
        guard !affected.isEmpty else { return }
        handler(affected)
    }
}

public final class FileSystemWatcher: Sendable {
    public static let defaultLatency: TimeInterval = 2

    private struct State {
        var stream: FSEventStreamRef?
        var watchedPaths: [String] = []
        var isStarted = false
    }

    private let folderPath: String
    private let latency: TimeInterval
    private let matcher: GitChangeMatcher
    private let box: WatcherCallbackBox
    private let queue = DispatchQueue(label: "io.github.hcuffy.beth.file-system-watcher", qos: .utility)
    private let state = Mutex(State())

    public init(path: String, latency: TimeInterval = FileSystemWatcher.defaultLatency, handler: @escaping @Sendable (Set<String>) -> Void) {
        let matcher = GitChangeMatcher(folderPath: path)
        self.folderPath = path
        self.latency = latency
        self.matcher = matcher
        self.box = WatcherCallbackBox(matcher: matcher, handler: handler)
    }

    deinit {
        stop()
    }

    public var isRunning: Bool { state.withLock { $0.stream != nil } }

    public func start() {
        state.withLock { state in
            guard !state.isStarted else { return }
            state.isStarted = true
            open(&state)
        }
    }

    public func update(gitDirectories: [String: String]) {
        matcher.update(gitDirectories: gitDirectories)
        let paths = watchedPaths
        state.withLock { state in
            guard state.isStarted, state.watchedPaths != paths else { return }
            close(&state)
            open(&state)
        }
    }

    public func stop() {
        state.withLock { state in
            state.isStarted = false
            close(&state)
        }
    }

    private var watchedPaths: [String] {
        [folderPath] + matcher.externalDirectories
    }

    private func open(_ state: inout State) {
        let paths = watchedPaths
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(box).toOpaque(),
            retain: { info in
                guard let info else { return nil }
                _ = Unmanaged<WatcherCallbackBox>.fromOpaque(info).retain()
                return UnsafeRawPointer(info)
            },
            release: { info in
                guard let info else { return }
                Unmanaged<WatcherCallbackBox>.fromOpaque(info).release()
            },
            copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, count, paths, _, _ in
            guard let info else { return }
            let box = Unmanaged<WatcherCallbackBox>.fromOpaque(info).takeUnretainedValue()
            let changed = unsafeBitCast(paths, to: NSArray.self) as? [String] ?? []
            box.deliver(Array(changed.prefix(count)))
        }
        let flags = UInt32(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer)
        guard
            let created = FSEventStreamCreate(
                nil,
                callback,
                &context,
                paths as CFArray,
                FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
                latency,
                flags
            )
        else {
            return
        }
        FSEventStreamSetDispatchQueue(created, queue)
        FSEventStreamStart(created)
        state.stream = created
        state.watchedPaths = paths
    }

    private func close(_ state: inout State) {
        guard let running = state.stream else { return }
        FSEventStreamStop(running)
        FSEventStreamInvalidate(running)
        queue.sync {}
        FSEventStreamRelease(running)
        state.stream = nil
        state.watchedPaths = []
    }
}
