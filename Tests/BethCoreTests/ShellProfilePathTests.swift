import Foundation
import Testing

@testable import BethCore

struct ShellProfilePathTests {
    private func makeHome() throws -> String {
        let home = NSTemporaryDirectory() + "beth-home-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        return home
    }

    private func request(_ home: String) -> ShellProfilePathRequest {
        ShellProfilePathRequest(directory: home + "/.local/bin", home: home)
    }

    @Test func lineUsesTheHomeVariable() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(atPath: home) }
        #expect(ShellProfilePath.exportLine(for: request(home)) == "export PATH=\"$HOME/.local/bin:$PATH\"")
    }

    @Test func lineKeepsFoldersOutsideHome() {
        let line = ShellProfilePath.exportLine(for: ShellProfilePathRequest(directory: "/opt/tools/bin", home: "/Users/example"))
        #expect(line == "export PATH=\"/opt/tools/bin:$PATH\"")
    }

    @Test func missingProfileIsCreatedWithTheLine() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(atPath: home) }
        let plan = ShellProfilePath.plan(request(home))
        #expect(plan.action == .append)
        #expect(plan.summary.contains(plan.line))
        try ShellProfilePath.apply(plan, home: home)
        let content = try String(contentsOfFile: home + "/.zprofile", encoding: .utf8)
        #expect(content.contains(plan.line))
        #expect(ShellProfilePath.plan(request(home)).action == .alreadyPresent)
    }

    @Test func existingProfileIsBackedUpAndKept() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(atPath: home) }
        try "export EDITOR=vi".write(toFile: home + "/.zprofile", atomically: true, encoding: .utf8)
        let plan = ShellProfilePath.plan(request(home))
        try ShellProfilePath.apply(plan, home: home)
        let content = try String(contentsOfFile: home + "/.zprofile", encoding: .utf8)
        #expect(content.hasPrefix("export EDITOR=vi\n"))
        #expect(content.hasSuffix(plan.line + "\n"))
        let backups = try FileManager.default.contentsOfDirectory(atPath: home).filter { $0.hasPrefix(".zprofile.beth-backup-") }
        #expect(backups.count == 1)
        #expect(try String(contentsOfFile: home + "/" + (backups.first ?? ""), encoding: .utf8) == "export EDITOR=vi")
    }

    @Test func symlinkedProfileInsideHomeIsFollowed() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(atPath: home) }
        try FileManager.default.createDirectory(atPath: home + "/dotfiles", withIntermediateDirectories: true)
        try "".write(toFile: home + "/dotfiles/zprofile", atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(atPath: home + "/.zprofile", withDestinationPath: home + "/dotfiles/zprofile")
        let plan = ShellProfilePath.plan(request(home))
        try ShellProfilePath.apply(plan, home: home)
        #expect(try String(contentsOfFile: home + "/dotfiles/zprofile", encoding: .utf8).contains(plan.line))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: home + "/.zprofile") == home + "/dotfiles/zprofile")
    }

    @Test func symlinkOutsideHomeIsRefused() throws {
        let home = try makeHome()
        let outside = try makeHome()
        defer {
            try? FileManager.default.removeItem(atPath: home)
            try? FileManager.default.removeItem(atPath: outside)
        }
        try "".write(toFile: outside + "/zprofile", atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(atPath: home + "/.zprofile", withDestinationPath: outside + "/zprofile")
        let plan = ShellProfilePath.plan(request(home))
        #expect(!plan.canApply)
        #expect(throws: HelperInstallError.notApplicable) { try ShellProfilePath.apply(plan, home: home) }
    }
}
