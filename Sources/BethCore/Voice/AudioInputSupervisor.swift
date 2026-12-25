import Foundation
import Synchronization

public protocol AudioInputDevice: AnyObject, Sendable {
    func install() throws(VoiceError)
    func uninstall()
}

public final class AudioInputSupervisor: Sendable {
    public static let rebuildAttempts = 3

    private let device: any AudioInputDevice
    private let pause: @Sendable () -> Void
    private let isRunning = Mutex(false)

    public init(device: any AudioInputDevice, pause: @escaping @Sendable () -> Void = { Thread.sleep(forTimeInterval: 0.3) }) {
        self.device = device
        self.pause = pause
    }

    public func start() throws(VoiceError) {
        let failure: VoiceError? = isRunning.withLock { running in
            do throws(VoiceError) {
                try device.install()
                running = true
                return nil
            } catch {
                return error
            }
        }
        if let failure { throw failure }
    }

    public func stop() {
        isRunning.withLock { running in
            guard running else { return }
            running = false
            device.uninstall()
        }
    }

    public func rebuild() -> VoiceError? {
        var failure: VoiceError?
        for attempt in 1...Self.rebuildAttempts {
            failure = isRunning.withLock { running in
                guard running else { return nil }
                device.uninstall()
                do throws(VoiceError) {
                    try device.install()
                    return nil
                } catch {
                    return error
                }
            }
            guard failure != nil else { return nil }
            if attempt < Self.rebuildAttempts { pause() }
        }
        stop()
        return .failed("The audio device changed and the microphone could not be restarted.")
    }
}
