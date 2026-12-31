import AppKit
import BethCore
import SwiftUI
import Testing

@testable import Beth

@MainActor
private struct HeaderCopy {
    let host: ConnectorHost
    let pasteboard = NSPasteboard.withUniqueName()
    let window: NSWindow

    init() throws {
        let defaults = try #require(UserDefaults(suiteName: "beth-header-copy-\(UUID().uuidString)"))
        host = ConnectorHost(
            settings: ConnectorSettings(userDefaults: defaults), secretStore: InMemorySecretStore(), supervisor: .untracked())
        window = NSWindow(
            contentRect: NSRect(x: -10_000, y: -10_000, width: 600, height: 300), styleMask: [.borderless], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: RemoteConnectorSetupSection(host: host, pasteboard: pasteboard))
        window.orderFrontRegardless()
    }

    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(150))
        window.contentView?.layoutSubtreeIfNeeded()
    }

    private func send(_ type: NSEvent.EventType, at location: NSPoint) throws {
        let event = try #require(
            NSEvent.mouseEvent(
                with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        window.sendEvent(event)
    }

    func clickCopy() async throws -> String? {
        try await settle()
        let content = try #require(window.contentView)
        let frames = content.subviews.filter { String(describing: type(of: $0)).contains("FocusRing") }.map {
            $0.convert($0.bounds, to: nil)
        }
        #expect(frames.count == 2)
        let header = try #require(frames.min { $0.midY < $1.midY })
        let center = NSPoint(x: header.midX, y: header.midY)
        pasteboard.clearContents()
        try send(.leftMouseDown, at: center)
        try send(.leftMouseUp, at: center)
        try await settle()
        return pasteboard.string(forType: .string)
    }
}

@MainActor
@Suite(.serialized)
struct ConnectorHeaderCopyWiringTests {
    @Test func theButtonEnablesOnTheFirstTokenAndCopiesTheRotatedOne() async throws {
        let header = try HeaderCopy()
        defer { header.pasteboard.releaseGlobally() }
        #expect(try await header.clickCopy() == nil)
        let first = try #require(header.host.rotateToken())
        #expect(try await header.clickCopy() == "Authorization: Bearer \(first)")
        let second = try #require(header.host.rotateToken())
        #expect(second != first)
        #expect(try await header.clickCopy() == "Authorization: Bearer \(second)")
    }

    @Test func turningTheConnectorOnEnablesTheButton() async throws {
        let header = try HeaderCopy()
        defer { header.pasteboard.releaseGlobally() }
        #expect(try await header.clickCopy() == nil)
        header.host.settings.isEnabled = true
        header.host.start(
            data: ConnectorDataSource(
                liveSessions: { [] }, today: { ConnectorTodayInput(now: Date(), meetings: nil, inboxItems: [], timer: nil) },
                writes: ConnectorWriteActions(
                    approve: { _ in .rejected }, addTask: { _ throws(LocalTaskError) in throw LocalTaskError.tooManyTasks })))
        #expect(try await header.clickCopy()?.hasPrefix("Authorization: Bearer ") == true)
        await header.host.shutdown()
    }
}
