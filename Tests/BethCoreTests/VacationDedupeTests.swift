import Foundation
import Testing

@testable import BethCore

@MainActor
struct VacationDedupeTests {
    private func enabled() throws -> VacationStoreFixture {
        let fixture = try VacationStoreFixture.make()
        fixture.client.direct.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        return fixture
    }

    @Test func followUpMessagesFromTheSamePersonGetNoSecondReply() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        fixture.incoming("1800000200.000100")
        fixture.incoming("1800000300.000100")
        await fixture.store.poll()
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
    }

    @Test func theDedupeSurvivesARestart() async throws {
        let first = try enabled()
        defer { first.cleanUp() }
        first.incoming("1800000050.000100")
        await first.store.poll()
        #expect(first.client.posts.count == 1)
        let second = try first.restarted()
        second.incoming("1800000200.000100")
        second.store.start()
        await second.store.poll()
        #expect(second.store.isEnabled)
        #expect(second.store.replied.map(\.key) == ["dm:D000A"])
        #expect(second.client.posts.count == 1)
    }

    @Test func aMentionThreadIsAnsweredOnceAcrossARestart() async throws {
        let first = try enabled()
        defer { first.cleanUp() }
        first.client.configure { $0.mentions = [VacationFixtures.mention("1800000050.000100")] }
        await first.store.poll()
        let second = try first.restarted()
        second.client.configure { $0.mentions = [VacationFixtures.mention("1800000090.000100", thread: "1800000050.000100")] }
        second.store.start()
        await second.store.poll()
        #expect(second.client.posts.count == 1)
    }

    @Test func turningVacationOffAndOnClearsTheDedupe() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        fixture.incoming("1800000200.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
        fixture.store.setEnabled(false)
        #expect(fixture.store.replied.isEmpty)
        #expect(fixture.store.status == .off)
        fixture.store.setEnabled(true)
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 2)
        #expect(fixture.store.replied.map(\.key) == ["dm:D000A"])
    }

    @Test func turningVacationOffClearsTheSavedState() async throws {
        let fixture = try enabled()
        defer { fixture.cleanUp() }
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(try VacationStorage(paths: BethSupportPaths(directory: fixture.directory)).load().replied.count == 1)
        fixture.store.setEnabled(false)
        #expect(try VacationStorage(paths: BethSupportPaths(directory: fixture.directory)).load() == VacationState())
    }

    @Test func savedStateIsIgnoredWhenTheToggleIsOff() async throws {
        let first = try enabled()
        defer { first.cleanUp() }
        first.incoming("1800000050.000100")
        await first.store.poll()
        first.settings.vacation.isEnabled = false
        let second = try first.restarted()
        second.store.start()
        #expect(second.store.replied.isEmpty)
        #expect(second.store.status == .off)
    }
}
