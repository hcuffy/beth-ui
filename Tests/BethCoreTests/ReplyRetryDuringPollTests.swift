import Foundation
import Synchronization
import Testing

@testable import BethCore

private final class FirstPostGate: Sendable {
    let posts = Mutex(0)
    let gate = AsyncStream.makeStream(of: Void.self)

    func hold(clearingErrorOf client: FakeFocusSlack) async {
        let number = posts.withLock { count in
            count += 1
            return count
        }
        if number == 1 {
            _ = await gate.stream.first { _ in true }
        } else {
            client.configure { $0.postError = nil }
        }
    }
}

@MainActor
@Suite struct ReplyRetryDuringPollTests {
    private func rejectFirstPost(of client: FakeFocusSlack) -> FirstPostGate {
        let held = FirstPostGate()
        client.configure { state in
            state.channels = [FocusFixtures.channel()]
            state.postError = .unauthorized
            state.onPost = { [weak client] in
                guard let client else { return }
                await held.hold(clearingErrorOf: client)
            }
        }
        return held
    }

    @Test func aRejectedFocusPollInFlightCannotBlockSendsAfterRetry() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        let held = rejectFirstPost(of: fixture.client)
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        let earlier = Task { await fixture.store.poll() }
        #expect(await eventually { held.posts.withLock { $0 } == 1 })
        fixture.store.retry()
        await settle()
        held.gate.continuation.yield()
        await earlier.value
        #expect(fixture.client.posts.count == 2)
        #expect(fixture.store.slackProblem == nil)
        fixture.store.setEnabled(false)
    }

    @Test func aRejectedVacationPollInFlightCannotBlockSendsAfterRetry() async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        let held = rejectFirstPost(of: fixture.client.direct)
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        let earlier = Task { await fixture.store.poll() }
        #expect(await eventually { held.posts.withLock { $0 } == 1 })
        fixture.store.retry()
        await settle()
        held.gate.continuation.yield()
        await earlier.value
        #expect(fixture.client.posts.count == 2)
        #expect(fixture.store.slackProblem == nil)
        fixture.store.setEnabled(false)
    }
}
