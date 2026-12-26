import Foundation
import Testing

@testable import BethCore

@MainActor
struct VacationSessionTests {
    private func enabled() throws -> VacationStoreFixture {
        let fixture = try VacationStoreFixture.make()
        fixture.client.direct.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.client.configure { $0.postDelay = .milliseconds(150) }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        return fixture
    }

    @Test func aReplyFinishingAfterTurningOffIsNotSaved() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        let poll = Task { await fixture.store.poll() }
        #expect(await eventually { fixture.client.postsStarted == 1 })
        fixture.store.setEnabled(false)
        await poll.value
        #expect(fixture.store.replied.isEmpty)
        #expect(fixture.store.status == .off)
        #expect(try VacationStorage(paths: BethSupportPaths(directory: fixture.directory)).load() == VacationState())
    }

    @Test func aReplyFromAnOlderSessionIsNotSavedIntoTheNewOne() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        let poll = Task { await fixture.store.poll() }
        #expect(await eventually { fixture.client.postsStarted == 1 })
        fixture.store.setEnabled(false)
        fixture.store.setEnabled(true)
        await poll.value
        #expect(fixture.store.replied.isEmpty)
        #expect(fixture.store.isEnabled)
        #expect(try VacationStorage(paths: BethSupportPaths(directory: fixture.directory)).load().replied.isEmpty)
    }

    @Test func aFailureFromAnOlderSessionRaisesNoProblem() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.postError = .remote(code: "channel_not_found") }
        let poll = Task { await fixture.store.poll() }
        #expect(await eventually { fixture.client.postsStarted == 1 })
        fixture.store.setEnabled(false)
        fixture.store.setEnabled(true)
        await poll.value
        #expect(fixture.store.status == .active(replies: 0))
    }
}
