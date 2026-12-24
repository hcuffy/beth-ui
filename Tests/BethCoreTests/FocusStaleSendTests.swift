import Foundation
import Testing

@testable import BethCore

@MainActor
struct FocusStaleSendTests {
    private func enabled() throws -> FocusStoreFixture {
        let fixture = try FocusStoreFixture.make()
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        return fixture
    }

    @Test func turningFocusOffDuringAPollSendsNothing() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        let store = fixture.store
        fixture.client.configure { $0.onHistory = { await store.setEnabled(false) } }
        await store.poll()
        #expect(fixture.client.posts.isEmpty)
    }

    @Test func vacationStartingDuringAPollSendsNothing() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        let settings = fixture.settings
        fixture.client.configure { $0.onHistory = { await MainActor.run { settings.vacation.isEnabled = true } } }
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
    }

    @Test func focusTurnedOffAndOnDuringAPollSendsNothing() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        let (store, clock) = (fixture.store, fixture.clock)
        fixture.client.configure {
            $0.onHistory = {
                await MainActor.run {
                    store.setEnabled(false)
                    clock.advance(by: 600)
                    store.setEnabled(true)
                }
            }
        }
        await store.poll()
        #expect(fixture.client.posts.isEmpty)
    }
}
