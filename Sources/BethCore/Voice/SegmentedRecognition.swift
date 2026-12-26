import Foundation

public protocol RecognitionSegment: Sendable {
    associatedtype Buffer

    var events: AsyncStream<VoiceCaptureEvent> { get }

    func append(_ buffer: Buffer) -> Duration
    func finish() async throws
    func abort() async
}

public actor SegmentedRecognition<Segment: RecognitionSegment> {
    private let route: SegmentRoute<Segment>
    private let deadline: @Sendable () async -> Void
    private let open: @Sendable () async throws -> Segment
    private var retirement: Task<Void, Never>?
    private var isRotating = false
    private var isStopped = false

    public init(
        output: AsyncStream<VoiceCaptureEvent>.Continuation,
        deadline: @escaping @Sendable () async -> Void = { try? await Task.sleep(for: .seconds(2)) },
        open: @escaping @Sendable () async throws -> Segment
    ) {
        route = SegmentRoute(output: output)
        self.deadline = deadline
        self.open = open
    }

    public func start() async throws {
        let segment = try await open()
        guard !isStopped else { return abandon(segment) }
        _ = route.replace(with: segment)
    }

    public nonisolated func send(_ buffer: Segment.Buffer) {
        route.send(buffer)
    }

    public func rotate() async {
        guard !isRotating, !isStopped, route.hasAudio else { return }
        isRotating = true
        defer { isRotating = false }
        do {
            let next = try await open()
            guard !isStopped else { return abandon(next) }
            guard let previous = route.replace(with: next) else { return }
            let retiring = Task { await self.retire(previous) }
            retirement = retiring
            await retiring.value
        } catch {
            route.output.yield(.ended(.failed("Speech recognition stopped. Try again.")))
        }
    }

    public func stop() async {
        guard !isStopped else { return }
        isStopped = true
        let current = route.close()
        if let current { await retire(current) }
        await retirement?.value
        route.output.finish()
    }

    private func abandon(_ segment: Segment) {
        Task { await segment.abort() }
    }

    private func retire(_ slot: SegmentRoute<Segment>.Slot) async {
        let segment = slot.segment
        guard slot.hasAudio else {
            slot.reader.cancel()
            return abandon(segment)
        }
        let output = route.output
        let isDrained = await Self.finishes(before: deadline) {
            do {
                try await segment.finish()
            } catch {
                output.yield(.ended(.failed("Speech recognition stopped. Try again.")))
                await segment.abort()
                slot.reader.cancel()
            }
            await slot.reader.value
        }
        guard !isDrained else { return }
        output.yield(.ended(.failed("Speech recognition stopped. Try again.")))
        slot.reader.cancel()
        abandon(segment)
    }

    private static func finishes(
        before deadline: @escaping @Sendable () async -> Void, _ work: @escaping @Sendable () async -> Void
    ) async -> Bool {
        let (outcome, continuation) = AsyncStream.makeStream(of: Bool.self)
        Task {
            await work()
            continuation.yield(true)
        }
        let timer = Task {
            await deadline()
            continuation.yield(false)
        }
        var iterator = outcome.makeAsyncIterator()
        let isFinished = await iterator.next() ?? false
        timer.cancel()
        return isFinished
    }
}

private final class SegmentRoute<Segment: RecognitionSegment>: @unchecked Sendable {
    struct Slot: Sendable {
        let number: Int
        let segment: Segment
        let reader: Task<Void, Never>
        var hasAudio = false
    }

    let output: AsyncStream<VoiceCaptureEvent>.Continuation
    private let lock = NSLock()
    private var current: Slot?
    private var latestReader: Task<Void, Never>?
    private var position: Duration = .zero
    private var count = 0

    init(output: AsyncStream<VoiceCaptureEvent>.Continuation) {
        self.output = output
    }

    var hasAudio: Bool { lock.withLock { current?.hasAudio ?? false } }

    func send(_ buffer: Segment.Buffer) {
        lock.withLock {
            guard let segment = current?.segment else { return }
            position += segment.append(buffer)
            current?.hasAudio = true
            output.yield(.position(position))
        }
    }

    func replace(with segment: Segment) -> Slot? {
        lock.withLock {
            let previous = current
            count += 1
            let reader = read(segment, number: count, offset: position)
            current = Slot(number: count, segment: segment, reader: reader)
            latestReader = reader
            return previous
        }
    }

    func close() -> Slot? {
        lock.withLock {
            defer { current = nil }
            return current
        }
    }

    private func read(_ segment: Segment, number: Int, offset: Duration) -> Task<Void, Never> {
        Task { [previous = latestReader, output] in
            await previous?.value
            for await event in segment.events {
                output.yield(event.shifted(by: offset))
            }
            if !Task.isCancelled, self.isCurrent(number) { output.finish() }
        }
    }

    private func isCurrent(_ number: Int) -> Bool {
        lock.withLock { current?.number == number }
    }
}
