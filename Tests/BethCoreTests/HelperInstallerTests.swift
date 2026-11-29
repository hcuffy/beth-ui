import Foundation
import Testing

@testable import BethCore

struct HelperInstallerTests {
    private func makeHome() throws -> String {
        let path = NSTemporaryDirectory() + "beth-install-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        return path
    }

    private let binary = "/Applications/Beth.app/Contents/Helpers/beth"

    @Test func createsTheLinkAndMissingFolder() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(atPath: home) }
        let link = HelperInstaller.defaultLinkPath(home: home)
        let plan = HelperInstaller.plan(binary: binary, linkPath: link)
        #expect(plan.action == .create)
        #expect(plan.createsDirectory)
        #expect(plan.summary.contains { $0.contains("will be created") })
        try HelperInstaller.apply(plan)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link) == binary)
        #expect(HelperInstaller.plan(binary: binary, linkPath: link).action == .alreadyInstalled)
    }

    @Test func refusesARegularFile() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(atPath: home) }
        let link = home + "/beth"
        FileManager.default.createFile(atPath: link, contents: Data("x".utf8))
        let plan = HelperInstaller.plan(binary: binary, linkPath: link)
        guard case .refuse = plan.action else {
            Issue.record("expected refusal")
            return
        }
        #expect(throws: HelperInstallError.notApplicable) { try HelperInstaller.apply(plan) }
        #expect(FileManager.default.contents(atPath: link) == Data("x".utf8))
    }

    @Test func replacesOnlySymlinksIntoABethApp() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(atPath: home) }
        let link = home + "/beth"
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "/Users/example/Old/Beth.app/Contents/Helpers/beth")
        let replace = HelperInstaller.plan(binary: binary, linkPath: link)
        #expect(replace.action == .replaceSymlink(currentTarget: "/Users/example/Old/Beth.app/Contents/Helpers/beth"))
        try HelperInstaller.apply(replace)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link) == binary)
        try FileManager.default.removeItem(atPath: link)
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "/usr/local/bin/other")
        guard case .refuse = HelperInstaller.plan(binary: binary, linkPath: link).action else {
            Issue.record("expected refusal")
            return
        }
    }

    @Test func pathHelpers() {
        #expect(HelperInstaller.isOnPath(directory: "/home/user/.local/bin", searchDirectories: ["/usr/bin", "/home/user/.local/bin/"]))
        #expect(!HelperInstaller.isOnPath(directory: "/home/user/.local/bin", searchDirectories: ["/usr/bin"]))
        #expect(TerminalLaunch.prependingPath("/a", to: "/b:/a:/c") == "/a:/b:/c")
        #expect(TerminalLaunch.prependingPath("/a", to: nil) == "/a")
        #expect(TerminalLaunch.prependingPath("/a", to: "/a:/b") == "/a:/b")
        let environment = TerminalLaunch.shellEnvironment(base: ["PATH": "/usr/bin"], helperDirectory: "/x")
        #expect(environment.contains("PATH=/x:/usr/bin"))
        #expect(!TerminalLaunch.shellEnvironment(base: ["PATH": "/usr/bin"]).contains("PATH=/x:/usr/bin"))
    }

    @Test func bundledBinaryNeedsAnExecutable() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(atPath: home) }
        #expect(HelperInstaller.bundledBinary(bundlePath: home) == nil)
        let directory = home + "/Contents/Helpers"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: directory + "/beth", contents: Data("x".utf8), attributes: [.posixPermissions: 0o755])
        #expect(HelperInstaller.bundledDirectory(bundlePath: home) == directory)
    }
}
