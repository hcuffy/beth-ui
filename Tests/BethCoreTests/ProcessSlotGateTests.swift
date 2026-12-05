import Synchronization
import Testing

@testable import BethCore

struct ProcessSlotGateTests {
    @Test func grantsUpToTheLimitThenQueuesInOrder() {
        let gate = ProcessSlotGate(limit: 2)
        let granted = Mutex<[Int]>([])
        for index in 1...4 { gate.acquire { granted.withLock { $0.append(index) } } }
        #expect(granted.withLock { $0 } == [1, 2])
        gate.release()
        #expect(granted.withLock { $0 } == [1, 2, 3])
        gate.release()
        #expect(granted.withLock { $0 } == [1, 2, 3, 4])
    }

    @Test func aReleaseWithNobodyWaitingFreesTheSlotAgain() {
        let gate = ProcessSlotGate(limit: 1)
        let granted = Mutex(0)
        gate.acquire { granted.withLock { $0 += 1 } }
        gate.release()
        gate.acquire { granted.withLock { $0 += 1 } }
        #expect(granted.withLock { $0 } == 2)
    }
}
