import Foundation
import Testing

@testable import BethCore

@MainActor
struct AutoReplyStorageFailureTests {
    nonisolated private static let badContents = ["not json", #"{"version":99,"entries":[],"replied":[]}"#]

    private func write(_ content: String, named name: String, in directory: String) throws {
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try content.write(toFile: directory + "/" + name, atomically: true, encoding: .utf8)
    }

    private func setWritable(_ isWritable: Bool, _ directory: String) throws {
        try FileManager.default.setAttributes([.posixPermissions: isWritable ? 0o700 : 0o500], ofItemAtPath: directory)
    }

    @Test(arguments: badContents) func focusSendsNothingAndShowsWhyForABadFile(content: String) async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        try write(content, named: "focus-pending.json", in: fixture.directory)
        fixture.store.setEnabled(true)
        fixture.settings.focusAutoReplyEnabled = true
        fixture.incoming("1800000010.000000")
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
        #expect(fixture.store.storageProblem?.contains("focus-pending.json") == true)
        #expect(fixture.store.status.line.hasPrefix("Automatic replies are stopped."))
    }

    @Test func focusSendsNothingWhenItCannotSave() async throws {
        let fixture = try FocusStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        try setWritable(false, fixture.directory)
        defer { try? setWritable(true, fixture.directory) }
        fixture.incoming("1800000010.000000")
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
        #expect(fixture.store.storageProblem != nil)
    }

    @Test(arguments: badContents) func vacationStaysOffAndShowsWhyForABadFile(content: String) async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.channels = [FocusFixtures.channel()] }
        try write(content, named: "vacation.json", in: fixture.directory)
        fixture.store.setEnabled(true)
        #expect(!fixture.store.isEnabled)
        #expect(fixture.store.status.line.hasPrefix("Automatic replies are stopped."))
    }

    @Test func enabledVacationSendsNothingForABadFile() async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.channels = [FocusFixtures.channel()] }
        try write("not json", named: "vacation.json", in: fixture.directory)
        fixture.settings.vacation.isEnabled = true
        fixture.incoming("1800000010.000000")
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
        #expect(fixture.store.storageProblem != nil)
    }

    @Test func vacationSendsNothingWhenItCannotSave() async throws {
        let fixture = try VacationStoreFixture.make()
        defer { fixture.cleanUp() }
        fixture.client.direct.configure { $0.channels = [FocusFixtures.channel()] }
        fixture.store.setEnabled(true)
        try setWritable(false, fixture.directory)
        defer { try? setWritable(true, fixture.directory) }
        fixture.incoming("1800000010.000000")
        await fixture.store.poll()
        #expect(fixture.client.posts.isEmpty)
        #expect(fixture.store.storageProblem != nil)
    }

    @Test func bothSendWhenTheFilesAreFine() async throws {
        let focus = try FocusStoreFixture.make()
        let vacation = try VacationStoreFixture.make()
        defer {
            focus.cleanUp()
            vacation.cleanUp()
        }
        focus.client.configure { $0.channels = [FocusFixtures.channel()] }
        vacation.client.direct.configure { $0.channels = [FocusFixtures.channel()] }
        focus.store.setEnabled(true)
        vacation.store.setEnabled(true)
        focus.incoming("1800000010.000000")
        vacation.incoming("1800000010.000000")
        await focus.store.poll()
        await vacation.store.poll()
        #expect(focus.client.posts.count == 1)
        #expect(vacation.client.posts.count == 1)
    }
}
