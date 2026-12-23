import Foundation
import MetricKit
import Synchronization
import Testing

@testable import BethCore

private final class FakeMetricManager: MetricKitManaging {
    private let events = Mutex<[String]>([])

    var log: [String] { events.withLock { $0 } }

    func add(_ subscriber: any MXMetricManagerSubscriber) {
        events.withLock { $0.append("add") }
    }

    func remove(_ subscriber: any MXMetricManagerSubscriber) {
        events.withLock { $0.append("remove") }
    }
}

struct MetricKitReceiverTests {
    private func makeReceiver(_ manager: FakeMetricManager) -> MetricKitReceiver {
        let store = MetricKitDiagnosticStore(url: URL(fileURLWithPath: NSTemporaryDirectory() + UUID().uuidString + ".json"))
        return MetricKitReceiver(recorder: MetricKitDiagnosticRecorder(store: store), manager: manager)
    }

    @Test func registersOnStartAndUnregistersOnStop() {
        let manager = FakeMetricManager()
        let receiver = makeReceiver(manager)
        #expect(!receiver.isRegistered)
        receiver.start()
        #expect(receiver.isRegistered)
        receiver.stop()
        #expect(!receiver.isRegistered)
        #expect(manager.log == ["add", "remove"])
    }

    @Test func startingTwiceRegistersOnce() {
        let manager = FakeMetricManager()
        let receiver = makeReceiver(manager)
        receiver.start()
        receiver.start()
        receiver.stop()
        receiver.stop()
        #expect(manager.log == ["add", "remove"])
    }

    @Test func stoppingBeforeStartingDoesNothing() {
        let manager = FakeMetricManager()
        makeReceiver(manager).stop()
        #expect(manager.log.isEmpty)
    }

    @Test func canRegisterAgainAfterStopping() {
        let manager = FakeMetricManager()
        let receiver = makeReceiver(manager)
        receiver.start()
        receiver.stop()
        receiver.start()
        #expect(manager.log == ["add", "remove", "add"])
    }

    @Test func concurrentStartsRegisterOnce() async {
        let manager = FakeMetricManager()
        let receiver = makeReceiver(manager)
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<20 { group.addTask { receiver.start() } }
        }
        #expect(manager.log == ["add"])
    }

    @Test func theRealManagerCanBeUsedAsTheDefault() {
        let receiver = MetricKitReceiver(
            recorder: MetricKitDiagnosticRecorder(store: MetricKitDiagnosticStore(url: URL(fileURLWithPath: "/nonexistent/x.json"))))
        #expect(!receiver.isRegistered)
    }
}
