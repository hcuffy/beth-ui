import Darwin
import Foundation
import Testing

@testable import BethCore

struct HelperSocketTests {
    private func makeDirectory() throws -> String {
        let path = "/tmp/bt-\(UUID().uuidString.prefix(8))"
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        return path
    }

    private func permissions(_ path: String) throws -> Int {
        try #require(FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int)
    }

    @Test func roundTripsOneRequestAndRemovesTheSocketOnStop() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let socketPath = directory + "/run/beth.sock"
        let server = HelperSocketServer(socketPath: socketPath) { request in
            let text = String(decoding: request, as: UTF8.self)
            return Data("echo:\(text)".utf8)
        }
        try server.start()
        defer { server.stop() }
        #expect(try permissions(directory + "/run") == 0o700)
        #expect(try permissions(socketPath) == 0o600)
        let request = try HelperCodec.encode(HelperRequest(command: "agents"))
        let reply = try await BlockingWork.runThrowing { try HelperSocketClient.send(request, socketPath: socketPath) }
        #expect(String(decoding: reply, as: UTF8.self) == "echo:" + String(decoding: request, as: UTF8.self))
        server.stop()
        #expect(!FileManager.default.fileExists(atPath: socketPath))
    }

    @Test func clientReportsNotRunningWhenNobodyListens() {
        let missing = "/tmp/bt-missing-\(UUID().uuidString.prefix(8))/beth.sock"
        #expect(throws: HelperClientError.notRunning) { try HelperSocketClient.send(Data("{}\n".utf8), socketPath: missing) }
    }

    @Test func clientGivesUpAfterTheWaitingTime() {
        let missing = "/tmp/bt-missing-\(UUID().uuidString.prefix(8))/beth.sock"
        let start = ContinuousClock.now
        #expect(throws: HelperClientError.notRunning) { try HelperSocketClient.send(Data("{}\n".utf8), socketPath: missing, waiting: 0.4) }
        #expect(ContinuousClock.now - start >= .milliseconds(400))
    }

    @Test func clientConnectsWhenTheServerStartsDuringTheWait() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let socketPath = directory + "/late.sock"
        let server = HelperSocketServer(socketPath: socketPath) { _ in Data("late\n".utf8) }
        defer { server.stop() }
        let request = try HelperCodec.encode(HelperRequest(command: "agents"))
        let pending = Task { try await BlockingWork.runThrowing { try HelperSocketClient.send(request, socketPath: socketPath, waiting: 60) } }
        try await Task.sleep(for: .milliseconds(500))
        try server.start()
        let reply = try await pending.value
        #expect(String(decoding: reply, as: UTF8.self) == "late\n")
    }

    @Test func staleSocketIsReplacedButOtherFilesAreRefused() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let stalePath = directory + "/stale.sock"
        let first = HelperSocketServer(socketPath: stalePath) { _ in Data() }
        try first.start()
        let secondWhileRunning = HelperSocketServer(socketPath: stalePath) { _ in Data() }
        #expect(throws: HelperSocketError.alreadyRunning) { try secondWhileRunning.start() }
        first.stop()
        let filePath = directory + "/plain"
        FileManager.default.createFile(atPath: filePath, contents: Data("x".utf8))
        #expect(throws: HelperSocketError.notASocket) { try HelperSocketServer(socketPath: filePath) { _ in Data() }.start() }
        #expect(FileManager.default.fileExists(atPath: filePath))
    }

    @Test func stopCancelsTheHandlerAndDropsItsLateReply() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let socketPath = directory + "/stop.sock"
        let (entered, enteredContinuation) = AsyncStream.makeStream(of: Void.self)
        let (finished, finishedContinuation) = AsyncStream.makeStream(of: Bool.self)
        let server = HelperSocketServer(socketPath: socketPath) { _ in
            enteredContinuation.yield()
            try? await Task.sleep(for: .seconds(30))
            finishedContinuation.yield(Task.isCancelled)
            return Data("late\n".utf8)
        }
        try server.start()
        defer { server.stop() }
        let request = try HelperCodec.encode(HelperRequest(command: "agents"))
        let pending = Task { try await BlockingWork.runThrowing { try HelperSocketClient.send(request, socketPath: socketPath) } }
        _ = await entered.first { _ in true }
        server.stop()
        #expect(await finished.first { _ in true } == true)
        let reply = try? await pending.value
        #expect(reply?.isEmpty ?? true)
    }

    @Test func aRestartedServerAnswersAfterAStop() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let socketPath = directory + "/again.sock"
        let server = HelperSocketServer(socketPath: socketPath) { _ in Data("again\n".utf8) }
        try server.start()
        server.stop()
        try server.start()
        defer { server.stop() }
        let request = try HelperCodec.encode(HelperRequest(command: "agents"))
        let reply = try await BlockingWork.runThrowing { try HelperSocketClient.send(request, socketPath: socketPath) }
        #expect(String(decoding: reply, as: UTF8.self) == "again\n")
    }

    @Test func tooLongPathsAreRejected() {
        let path = "/tmp/" + String(repeating: "a", count: 120) + "/beth.sock"
        #expect(throws: HelperSocketError.pathTooLong) { try HelperSocketServer(socketPath: path) { _ in Data() }.start() }
    }
}
