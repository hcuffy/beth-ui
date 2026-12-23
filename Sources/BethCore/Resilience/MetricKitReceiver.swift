import Foundation
import Synchronization

#if canImport(MetricKit)
    import MetricKit

    public protocol MetricKitManaging: Sendable {
        func add(_ subscriber: any MXMetricManagerSubscriber)
        func remove(_ subscriber: any MXMetricManagerSubscriber)
    }

    extension MXMetricManager: MetricKitManaging {}

    public final class MetricKitReceiver: NSObject, MXMetricManagerSubscriber, Sendable {
        private let manager: any MetricKitManaging
        private let recorder: MetricKitDiagnosticRecorder
        private let registration = Mutex(false)

        public init(recorder: MetricKitDiagnosticRecorder, manager: any MetricKitManaging = MXMetricManager.shared) {
            self.recorder = recorder
            self.manager = manager
        }

        public var isRegistered: Bool { registration.withLock { $0 } }

        public func start() {
            let shouldAdd = registration.withLock { isRegistered -> Bool in
                guard !isRegistered else { return false }
                isRegistered = true
                return true
            }
            if shouldAdd { manager.add(self) }
        }

        public func stop() {
            let shouldRemove = registration.withLock { isRegistered -> Bool in
                guard isRegistered else { return false }
                isRegistered = false
                return true
            }
            if shouldRemove { manager.remove(self) }
        }

        public func didReceive(_ payloads: [MXDiagnosticPayload]) {
            let documents = payloads.map {
                MetricKitPayload(json: $0.jsonRepresentation(), begin: $0.timeStampBegin, end: $0.timeStampEnd)
            }
            Task { [recorder] in await recorder.record(payloads: documents) }
        }
    }
#endif
