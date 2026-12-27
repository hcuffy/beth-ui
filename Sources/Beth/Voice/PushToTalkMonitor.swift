import AppKit
import BethCore
import CoreGraphics

@MainActor
final class PushToTalkMonitor {
    private var tracker: PushToTalkTracker
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var chordMonitors: [Any] = []
    var onSignal: ((PushToTalkSignal) -> Void)?

    init(key: PushToTalkKey) {
        tracker = PushToTalkTracker(key: key)
    }

    static var hasGlobalAccess: Bool { CGPreflightListenEventAccess() }

    @discardableResult
    static func requestGlobalAccess() -> Bool { CGRequestListenEventAccess() }

    func start() {
        guard globalMonitor == nil else { return }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let code = event.keyCode
            let flags = event.modifierFlags.rawValue
            MainActor.assumeIsolated { self?.handle(keyCode: code, flags: flags) }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let code = event.keyCode
            let flags = event.modifierFlags.rawValue
            MainActor.assumeIsolated { self?.handle(keyCode: code, flags: flags) }
            return event
        }
    }

    func stop() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        tracker.reset()
        syncChordMonitors()
    }

    func setKey(_ key: PushToTalkKey) {
        tracker = PushToTalkTracker(key: key)
        syncChordMonitors()
    }

    private func handle(keyCode: UInt16, flags: UInt) {
        let signal = tracker.handle(keyCode: keyCode, rawFlags: flags, at: Date())
        syncChordMonitors()
        guard let signal else { return }
        onSignal?(signal)
    }

    private func handleKeyDown() {
        let signal = tracker.handleKeyDown()
        syncChordMonitors()
        guard let signal else { return }
        onSignal?(signal)
    }

    private func syncChordMonitors() {
        guard tracker.isWatchingForChord else {
            chordMonitors.forEach(NSEvent.removeMonitor)
            chordMonitors = []
            return
        }
        guard chordMonitors.isEmpty else { return }
        let global = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleKeyDown() }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { self?.handleKeyDown() }
            return event
        }
        chordMonitors = [global, local].compactMap { $0 }
    }
}
