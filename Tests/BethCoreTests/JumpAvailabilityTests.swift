import Foundation
import Testing

@testable import BethCore

struct JumpAvailabilityTests {
    private let terminal = ResolvedApp(name: "Example", url: URL(fileURLWithPath: "/Applications/Example.app"))

    @Test func jumpNeedsPaneTerminalAndHerdr() {
        #expect(JumpContext(hasPane: true, terminal: terminal, isHerdrAvailable: true).canJump)
        #expect(!JumpContext(hasPane: false, terminal: terminal, isHerdrAvailable: true).canJump)
        #expect(!JumpContext(hasPane: true, terminal: nil, isHerdrAvailable: true).canJump)
        #expect(!JumpContext(hasPane: true, terminal: terminal, isHerdrAvailable: false).canJump)
    }
}
