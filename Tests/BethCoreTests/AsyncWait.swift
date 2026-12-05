import Foundation

@MainActor
func waitUntil(timeout: Duration = .seconds(5), condition: @MainActor () -> Bool) async -> Bool {
    let interval = Duration.milliseconds(10)
    for _ in 0..<Int(timeout / interval) {
        if condition() { return true }
        try? await Task.sleep(for: interval)
    }
    return condition()
}
