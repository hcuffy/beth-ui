import Foundation
import Testing

@testable import BethCore

@MainActor
struct VacationSafeModeTests {
    private let sleeper = FakeSleeper()

    private func makeFixture(supervisor: FeatureSupervisor) throws -> VacationStoreFixture {
        let sleeper = sleeper
        let fixture = try VacationStoreFixture.make(
            supervision: FocusSupervision(supervisor: supervisor, sleep: { try await sleeper.sleep($0) }, activeInterval: .seconds(60)))
        fixture.client.direct.configure { $0.channels = [FocusFixtures.channel()] }
        return fixture
    }

    @Test func safeModeSendsNoReply() async throws {
        let fixture = try makeFixture(supervisor: makeSupervisor(isSafeModeRequested: true))
        defer { fixture.cleanUp() }
        fixture.store.start()
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        fixture.client.configure { $0.mentions = [VacationFixtures.mention("1800000051.000100")] }
        await fixture.store.poll()
        await settle()
        #expect(fixture.client.posts.isEmpty)
        #expect(fixture.client.direct.directChannelCalls == 0)
        #expect(fixture.client.mentionCalls == 0)
        #expect(sleeper.durations.isEmpty)
        fixture.store.setEnabled(false)
    }

    @Test func safeModeShowsPausedInsteadOfAnswering() async throws {
        let supervisor = makeSupervisor(isSafeModeRequested: true)
        let fixture = try makeFixture(supervisor: supervisor)
        defer { fixture.cleanUp() }
        fixture.store.setEnabled(true)
        #expect(fixture.store.status == .paused)
        #expect(fixture.store.bannerText.hasPrefix("Vacation Mode is paused."))
        await supervisor.resume(.vacation)
        #expect(fixture.store.status == .active(replies: 0))
        #expect(fixture.store.bannerText.contains("Beth answers Slack messages"))
        fixture.store.setEnabled(false)
    }

    @Test func safeModeKeepsTheSavedToggle() async throws {
        let supervisor = makeSupervisor(isSafeModeRequested: true)
        let fixture = try makeFixture(supervisor: supervisor)
        defer { fixture.cleanUp() }
        fixture.store.start()
        fixture.store.setEnabled(true)
        #expect(fixture.settings.vacation.isEnabled)
        #expect(supervisor.health(of: .vacation) == .paused(.safeMode))
        fixture.store.setEnabled(false)
    }

    @Test func resumingAfterSafeModeStartsReplying() async throws {
        let supervisor = makeSupervisor(isSafeModeRequested: true)
        let fixture = try makeFixture(supervisor: supervisor)
        defer { fixture.cleanUp() }
        fixture.store.start()
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
        await supervisor.resume(.vacation)
        await fixture.store.poll()
        #expect(fixture.client.posts.count == 1)
        fixture.store.setEnabled(false)
    }

    @Test func aQuarantinedVacationSendsNothing() async throws {
        let supervisor = makeSupervisor(failedStarts: 1, during: .vacation)
        let fixture = try makeFixture(supervisor: supervisor)
        defer { fixture.cleanUp() }
        fixture.store.setEnabled(true)
        fixture.incoming("1800000050.000100")
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
    }

    @Test func vacationAppearsInTheWatchedList() throws {
        let supervisor = makeSupervisor()
        _ = try makeFixture(supervisor: supervisor)
        #expect(supervisor.supervisedFeatures.contains(.vacation))
        #expect(FeatureId.vacation.title == "Vacation Mode")
    }

    @Test func anEnabledVacationPollsEverySixtySeconds() async throws {
        let fixture = try makeFixture(supervisor: makeSupervisor())
        defer { fixture.cleanUp() }
        fixture.store.start()
        fixture.store.setEnabled(true)
        #expect(await eventually { sleeper.durations.count == 1 })
        #expect(sleeper.durations == [.seconds(60)])
        sleeper.wake()
        #expect(await eventually { sleeper.durations.count == 2 })
        fixture.store.setEnabled(false)
    }

    @Test func turningVacationOffEndsThePoll() async throws {
        let fixture = try makeFixture(supervisor: makeSupervisor())
        defer { fixture.cleanUp() }
        fixture.store.start()
        fixture.store.setEnabled(true)
        #expect(await eventually { sleeper.durations.count == 1 })
        fixture.store.setEnabled(false)
        sleeper.wake()
        await settle()
        #expect(sleeper.durations.count == 1)
    }

    @Test func aDisabledVacationNeverPolls() async throws {
        let fixture = try makeFixture(supervisor: makeSupervisor())
        defer { fixture.cleanUp() }
        fixture.store.start()
        await settle()
        #expect(sleeper.durations.isEmpty)
    }
}
