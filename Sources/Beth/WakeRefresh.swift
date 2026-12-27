import AppKit

@MainActor
enum WakeRefresh {
    private static var observer: NSObjectProtocol?

    static func observe(_ refresh: @escaping @MainActor @Sendable () -> Void) {
        guard observer == nil else { return }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in refresh() }
        }
    }
}
