import Foundation
import Testing

@testable import BethCore

struct InstallScriptTests {
    private struct Outcome {
        var status: Int32
        var didKeepOldApp: Bool
        var didInstallNewApp: Bool
    }

    private func install(quittingAfter checks: Int, timeout: Int, pgrepStatus: Int? = nil) async throws -> Outcome {
        let fixture = try HelperScriptFixture()
        defer { fixture.remove() }
        let root = fixture.directory
        let manager = FileManager.default
        for path in ["scripts", "build/Beth.app", "Applications/Beth.app", "tools"] {
            try manager.createDirectory(atPath: root + "/" + path, withIntermediateDirectories: true)
        }
        let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        try manager.copyItem(atPath: repository.path + "/scripts/installApp.sh", toPath: root + "/scripts/installApp.sh")
        try "old".write(toFile: root + "/Applications/Beth.app/marker", atomically: true, encoding: .utf8)
        try "new".write(toFile: root + "/build/Beth.app/newMarker", atomically: true, encoding: .utf8)
        let pgrep = "echo x >> \"\(root)/checks\"\n[ \"$(wc -l < \"\(root)/checks\")\" -le \(checks) ]"
        let tools = [
            "pgrep": pgrepStatus.map { "exit \($0)" } ?? pgrep,
            "osascript": "exit 0",
            "sleep": "exit 0",
        ]
        for (name, body) in tools {
            let path = root + "/tools/" + name
            try "#!/bin/sh\n\(body)\n".write(toFile: path, atomically: true, encoding: .utf8)
            try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        }
        let script = try fixture.script(
            "PATH=\"\(root)/tools:$PATH\" INSTALL_DIRECTORY=\"\(root)/Applications\" OPEN_AFTER_INSTALL=0 "
                + "QUIT_TIMEOUT_SECONDS=\(timeout) exec /bin/sh \"\(root)/scripts/installApp.sh\"")
        let result = try await ProcessCommandRunner(timeout: 60).run(CommandRequest(executable: script, arguments: []))
        return Outcome(
            status: result.exitCode, didKeepOldApp: manager.fileExists(atPath: root + "/Applications/Beth.app/marker"),
            didInstallNewApp: manager.fileExists(atPath: root + "/Applications/Beth.app/newMarker"))
    }

    @Test func anAppThatNeverQuitsIsNotRemoved() async throws {
        let result = try await install(quittingAfter: 100_000, timeout: 1)
        #expect(result.status != 0)
        #expect(result.didKeepOldApp)
    }

    @Test func aFailingProcessCheckInstallsNothing() async throws {
        let result = try await install(quittingAfter: 0, timeout: 1, pgrepStatus: 3)
        #expect(result.status != 0)
        #expect(result.didKeepOldApp)
        #expect(!result.didInstallNewApp)
    }

    @Test func anAppThatQuitsLateIsReplaced() async throws {
        let result = try await install(quittingAfter: 3, timeout: 1)
        #expect(result.status == 0)
        #expect(!result.didKeepOldApp)
        #expect(result.didInstallNewApp)
    }
}
