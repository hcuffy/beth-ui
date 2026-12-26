import Foundation
import Testing

@testable import BethCore

@MainActor
struct VacationExpiryTests {
    private func enabled(returningIn days: Int) throws -> VacationStoreFixture {
        let fixture = try VacationStoreFixture.make()
        fixture.client.direct.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.settings.vacation.returnDay = VacationFixtures.returnDay(days)
        fixture.settings.vacation.returnDateEnabled = true
        fixture.store.setEnabled(true)
        return fixture
    }

    private func advance(_ fixture: VacationStoreFixture, to date: Date) {
        fixture.clock.advance(by: date.timeIntervalSince(fixture.clock.now))
    }

    @Test func vacationRunsUntilTheLastMomentBeforeTheReturnDate() async throws {
        let fixture = try enabled(returningIn: 3)
        defer { fixture.cleanUp() }
        advance(fixture, to: VacationFixtures.day(3).addingTimeInterval(-1))
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(fixture.store.isEnabled)
        #expect(fixture.client.posts.count == 1)
    }

    @Test func vacationTurnsItselfOffWhenTheReturnDateStarts() async throws {
        let fixture = try enabled(returningIn: 3)
        defer { fixture.cleanUp() }
        advance(fixture, to: VacationFixtures.day(3))
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(!fixture.store.isEnabled)
        #expect(!fixture.settings.vacation.isEnabled)
        #expect(fixture.store.status == .off)
        #expect(fixture.client.posts.isEmpty)
        #expect(fixture.client.mentionCalls == 0)
    }

    @Test func expiryClearsTheSavedState() async throws {
        let fixture = try enabled(returningIn: 3)
        defer { fixture.cleanUp() }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        advance(fixture, to: VacationFixtures.day(4))
        await fixture.store.poll()
        #expect(fixture.store.replied.isEmpty)
        #expect(try VacationStorage(paths: BethSupportPaths(directory: fixture.directory)).load() == VacationState())
    }

    @Test func expiryHappensWhileTheAppWasClosed() throws {
        let first = try enabled(returningIn: 3)
        defer { first.cleanUp() }
        advance(first, to: VacationFixtures.day(5))
        let second = try first.restarted()
        #expect(second.settings.vacation.isEnabled)
        second.store.start()
        #expect(!second.settings.vacation.isEnabled)
        #expect(second.store.status == .off)
    }

    @Test func aReturnDateInThePastBlocksTurningVacationOn() throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.settings.vacation.returnDay = VacationFixtures.returnDay(-1)
        fixture.settings.vacation.returnDateEnabled = true
        #expect(!fixture.store.canEnable)
        fixture.store.setEnabled(true)
        #expect(!fixture.store.isEnabled)
    }

    @Test func aReturnDateTodayBlocksTurningVacationOn() throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.settings.vacation.returnDay = VacationFixtures.returnDay(0)
        fixture.settings.vacation.returnDateEnabled = true
        fixture.store.setEnabled(true)
        #expect(!fixture.store.isEnabled)
        #expect(fixture.store.earliestReturnDate == VacationFixtures.day(1))
    }

    @Test func withoutAReturnDateVacationNeverExpires() async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.store.setEnabled(true)
        advance(fixture, to: VacationFixtures.day(400))
        await fixture.store.poll()
        #expect(fixture.store.isEnabled)
    }

    @Test func turningTheReturnDateOffKeepsVacationRunning() async throws {
        let fixture = try enabled(returningIn: 3)
        defer { fixture.cleanUp() }
        fixture.settings.vacation.returnDateEnabled = false
        advance(fixture, to: VacationFixtures.day(10))
        await fixture.store.poll()
        #expect(fixture.store.isEnabled)
    }
}
