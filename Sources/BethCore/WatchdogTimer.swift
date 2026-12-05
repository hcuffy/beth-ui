import Foundation

struct WatchdogTimer: @unchecked Sendable {
    let item: DispatchWorkItem

    init(_ action: @escaping @Sendable () -> Void) {
        item = DispatchWorkItem(block: action)
    }

    func cancel() {
        item.cancel()
    }
}
