import AppKit
import BethCore
import CoreGraphics

@MainActor
final class PushToTalkMonitor {
    private var tracker: PushToTalkTracker
    private var globalMonitor: Any?
    private var localMonitor: Any?
    var onSignal: ((PushToTalkSignal) -> Void)?

    init(key: PushToTalkKey) {
        tracker = PushToTalkTracker(key: key)
    }

    static var hasGlobalAccess: Bool { CGPreflightListenEventAccess() }

    @discardableResult
    static func requestGlobalAccess() -> Bool { CGRequestListenEventAccess() }

    func start() {
        guard globalMonitor == nil else { return }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { [weak self] event in
            let isKeyDown = event.type == .keyDown
            let code = event.keyCode
            let flags = event.modifierFlags.rawValue
            MainActor.assumeIsolated { self?.handle(isKeyDown: isKeyDown, keyCode: code, flags: flags) }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { [weak self] event in
            let isKeyDown = event.type == .keyDown
            let code = event.keyCode
            let flags = event.modifierFlags.rawValue
            MainActor.assumeIsolated { self?.handle(isKeyDown: isKeyDown, keyCode: code, flags: flags) }
            return event
        }
    }

    func stop() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        tracker.reset()
    }

    func setKey(_ key: PushToTalkKey) {
        tracker = PushToTalkTracker(key: key)
    }

    private func handle(isKeyDown: Bool, keyCode: UInt16, flags: UInt) {
        let signal = isKeyDown ? tracker.handleKeyDown() : tracker.handle(keyCode: keyCode, rawFlags: flags, at: Date())
        guard let signal else { return }
        onSignal?(signal)
    }
}
