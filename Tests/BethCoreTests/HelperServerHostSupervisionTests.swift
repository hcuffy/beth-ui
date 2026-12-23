import Foundation
import Testing

@testable import BethCore

@MainActor
struct HelperServerHostSupervisionTests {
    private let directory = "/tmp/bt-host-\(UUID().uuidString.prefix(8))"
    private let supervisor = makeSupervisor()

    private var socketPath: String { directory + "/beth.sock" }

    private func makeHost() -> HelperServerHost {
        HelperServerHost(supervisor: supervisor, socketPath: socketPath)
    }

    private func blockTheSocketPath() throws {
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try Data().write(to: URL(fileURLWithPath: socketPath))
    }

    private let echo: HelperSocketServer.Handler = { $0 }

    @Test func aFreePathStartsTheServerAndKeepsTheFeatureRunning() {
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let host = makeHost()
        host.start(handler: echo)
        #expect(host.isRunning)
        #expect(supervisor.health(of: .helper) == .running)
        #expect(supervisor.supervisedFeatures.contains(.helper))
        host.stop()
        #expect(!host.isRunning)
    }

    @Test func aBlockedPathFaultsTheHelperAtOnceWithAReadableMessage() throws {
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try blockTheSocketPath()
        let host = makeHost()
        host.start(handler: echo)
        #expect(!host.isRunning)
        #expect(supervisor.health(of: .helper).isFaulted)
        #expect(supervisor.health(of: .helper).faultReport?.message == HelperSocketError.notASocket.message)
    }

    @Test func resumeStartsTheServerOnceThePathIsFree() async throws {
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try blockTheSocketPath()
        let host = makeHost()
        host.start(handler: echo)
        try FileManager.default.removeItem(atPath: socketPath)
        await supervisor.resume(.helper)
        #expect(host.isRunning)
        #expect(supervisor.health(of: .helper) == .running)
        host.stop()
    }

    @Test func resumeBeforeAnyStartDoesNothing() async {
        let host = makeHost()
        await supervisor.resume(.helper)
        #expect(!host.isRunning)
    }

    @Test func startingTwiceKeepsOneServer() {
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let host = makeHost()
        host.start(handler: echo)
        host.start(handler: echo)
        #expect(host.isRunning)
        #expect(supervisor.health(of: .helper) == .running)
        host.stop()
    }
}
