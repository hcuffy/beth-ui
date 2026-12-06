import Testing

actor PipeUsageLock {
    static let shared = PipeUsageLock()

    private struct Waiter {
        let isExclusive: Bool
        let continuation: CheckedContinuation<Void, Never>
    }

    private var sharedHolderCount = 0
    private var isHeldExclusively = false
    private var waiters: [Waiter] = []

    func acquire(isExclusive: Bool) async {
        if waiters.isEmpty, canGrant(isExclusive: isExclusive) {
            grant(isExclusive: isExclusive)
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(Waiter(isExclusive: isExclusive, continuation: continuation))
        }
    }

    func release(isExclusive: Bool) {
        if isExclusive { isHeldExclusively = false } else { sharedHolderCount -= 1 }
        while let next = waiters.first, canGrant(isExclusive: next.isExclusive) {
            waiters.removeFirst()
            grant(isExclusive: next.isExclusive)
            next.continuation.resume()
        }
    }

    private func canGrant(isExclusive: Bool) -> Bool {
        guard !isHeldExclusively else { return false }
        return isExclusive ? sharedHolderCount == 0 : true
    }

    private func grant(isExclusive: Bool) {
        if isExclusive { isHeldExclusively = true } else { sharedHolderCount += 1 }
    }
}

struct PipeUsageTrait: SuiteTrait, TestTrait, TestScoping {
    let isExclusive: Bool

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        await PipeUsageLock.shared.acquire(isExclusive: isExclusive)
        do {
            try await function()
        } catch {
            await PipeUsageLock.shared.release(isExclusive: isExclusive)
            throw error
        }
        await PipeUsageLock.shared.release(isExclusive: isExclusive)
    }
}

extension Trait where Self == PipeUsageTrait {
    static var usesPipes: Self { PipeUsageTrait(isExclusive: false) }
    static var countsPipes: Self { PipeUsageTrait(isExclusive: true) }
}
