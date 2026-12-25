import Synchronization
import Testing

@testable import BethCore

private final class FakeDevice: AudioInputDevice {
    let failures = Mutex(0)
    let installs = Mutex(0)
    let uninstalls = Mutex(0)

    func install() throws(VoiceError) {
        installs.withLock { $0 += 1 }
        let shouldFail = failures.withLock { remaining in
            defer { remaining -= 1 }
            return remaining > 0
        }
        if shouldFail { throw .noMicrophone }
    }

    func uninstall() {
        uninstalls.withLock { $0 += 1 }
    }
}

struct AudioInputSupervisorTests {
    private func started(_ device: FakeDevice) throws -> AudioInputSupervisor {
        let supervisor = AudioInputSupervisor(device: device, pause: {})
        try supervisor.start()
        return supervisor
    }

    @Test func aDeviceChangeRebuildsWithoutAFault() throws {
        let device = FakeDevice()
        let supervisor = try started(device)
        #expect(supervisor.rebuild() == nil)
        #expect(device.installs.withLock { $0 } == 2)
        #expect(device.uninstalls.withLock { $0 } == 1)
    }

    @Test func aDeviceThatIsBrieflyMissingIsRetried() throws {
        let device = FakeDevice()
        let supervisor = try started(device)
        device.failures.withLock { $0 = 2 }
        #expect(supervisor.rebuild() == nil)
        #expect(device.installs.withLock { $0 } == 4)
    }

    @Test func aFailedRebuildReportsAFault() throws {
        let device = FakeDevice()
        let supervisor = try started(device)
        device.failures.withLock { $0 = 10 }
        #expect(supervisor.rebuild() != nil)
        #expect(device.installs.withLock { $0 } == 4)
    }

    @Test func aStoppedInputIsNotRebuilt() throws {
        let device = FakeDevice()
        let supervisor = try started(device)
        supervisor.stop()
        #expect(supervisor.rebuild() == nil)
        #expect(device.installs.withLock { $0 } == 1)
    }

    @Test func aStartFailureIsThrown() {
        let device = FakeDevice()
        device.failures.withLock { $0 = 1 }
        #expect(throws: VoiceError.noMicrophone) { try AudioInputSupervisor(device: device, pause: {}).start() }
    }
}
