import Synchronization
import Testing

@testable import BethCore

private final class FakeSegment: RecognitionSegment {
    let events: AsyncStream<VoiceCaptureEvent>
    private let continuation: AsyncStream<VoiceCaptureEvent>.Continuation
    private let heard = Mutex<[String]>([])
    let isStuck: Bool
    private let onStuck: @Sendable () -> Void
    let aborts = Mutex(0)

    init(isStuck: Bool, onStuck: @escaping @Sendable () -> Void) {
        self.isStuck = isStuck
        self.onStuck = onStuck
        (events, continuation) = AsyncStream.makeStream(of: VoiceCaptureEvent.self)
    }

    func append(_ buffer: String) -> Duration {
        heard.withLock { $0.append(buffer) }
        return .seconds(1)
    }

    func finish() async throws {
        let words = heard.withLock { $0 }
        guard !isStuck, !words.isEmpty else {
            onStuck()
            await withCheckedContinuation { continuation in hung.withLock { $0.append(continuation) } }
            return
        }
        let audio = VoiceAudioRange(start: .zero, end: .seconds(words.count))
        continuation.yield(.transcript(words.joined(separator: " "), isFinal: true, audio: audio))
        continuation.finish()
    }

    func abort() async {
        aborts.withLock { $0 += 1 }
    }

    private let hung = Mutex<[CheckedContinuation<Void, Never>]>([])
}

private final class Segments: Sendable {
    let opened = Mutex<[FakeSegment]>([])
    let stuck: Set<Int>
    private let expiries = Mutex(0)

    init(stuck: Set<Int> = []) {
        self.stuck = stuck
    }

    func open() -> FakeSegment {
        opened.withLock { list in
            let segment = FakeSegment(isStuck: stuck.contains(list.count)) { self.expiries.withLock { $0 += 1 } }
            list.append(segment)
            return segment
        }
    }

    func deadline() async {
        while !claimExpiry() {
            do { try await Task.sleep(for: .milliseconds(1)) } catch { return }
        }
    }

    private func claimExpiry() -> Bool {
        expiries.withLock { pending in
            guard pending > 0 else { return false }
            pending -= 1
            return true
        }
    }

    var count: Int { opened.withLock { $0.count } }
}

private struct Recognition {
    let segments: Segments
    let recognition: SegmentedRecognition<FakeSegment>
    let finals: Task<[String], Never>

    init(stuck: Set<Int> = []) async throws {
        let segments = Segments(stuck: stuck)
        let (output, continuation) = AsyncStream.makeStream(of: VoiceCaptureEvent.self)
        self.segments = segments
        recognition = SegmentedRecognition(
            output: continuation,
            deadline: { await segments.deadline() },
            open: { segments.open() })
        finals = Task {
            var heard: [String] = []
            for await event in output {
                guard case .transcript(let text, true, let audio?) = event else { continue }
                heard.append("\(text)@\(audio.start.components.seconds)")
            }
            return heard
        }
        try await recognition.start()
    }
}

@Suite(.timeLimit(.minutes(1)))
struct SegmentedRecognitionTests {
    @Test func stoppingBeforeAnyAudioDoesNotWaitForResults() async throws {
        let probe = try await Recognition()
        await probe.recognition.stop()
        #expect(await probe.finals.value.isEmpty)
    }

    @Test func aSegmentWithoutAudioIsNotRotated() async throws {
        let probe = try await Recognition()
        await probe.recognition.rotate()
        #expect(probe.segments.count == 1)
        await probe.recognition.stop()
    }

    @Test func twoQuickRotationsKeepLaterAudioProducingFinals() async throws {
        let probe = try await Recognition()
        probe.recognition.send("one")
        async let first: Void = probe.recognition.rotate()
        async let second: Void = probe.recognition.rotate()
        _ = await (first, second)
        await probe.recognition.rotate()
        probe.recognition.send("two")
        await probe.recognition.rotate()
        probe.recognition.send("three")
        await probe.recognition.stop()
        #expect(await probe.finals.value == ["one@0", "two@1", "three@2"])
    }

    @Test func aStuckSegmentNeverBlocksTheNextOne() async throws {
        let probe = try await Recognition(stuck: [0])
        probe.recognition.send("lost")
        await probe.recognition.rotate()
        probe.recognition.send("kept")
        await probe.recognition.stop()
        #expect(await probe.finals.value == ["kept@1"])
    }

    @Test func stoppingDuringARotationReturns() async throws {
        let probe = try await Recognition(stuck: [0])
        probe.recognition.send("lost")
        let rotation = Task { await probe.recognition.rotate() }
        #expect(await waitUntil { probe.segments.count == 2 })
        await probe.recognition.stop()
        await rotation.value
        #expect(await probe.finals.value.isEmpty)
    }
}
