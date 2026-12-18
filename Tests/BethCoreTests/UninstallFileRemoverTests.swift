import Foundation
import Testing

@testable import BethCore

struct UninstallFileRemoverTests {
    @Test func removesFolderButKeepsBethBackupCopies() {
        let home = UninstallHome()
        let folder = home.home + "/Library/Application Support/Beth"
        home.write("a", to: folder + "/events.tsv")
        home.write("b", to: folder + "/nested/deep/file.json")
        home.write("c", to: folder + "/nested/settings.json.beth-backup-20260101-000000")
        let outcome = UninstallFileRemover(homeDirectory: home.home).remove(folder)
        #expect(outcome.failures.isEmpty)
        #expect(outcome.kept == [folder + "/nested/settings.json.beth-backup-20260101-000000"])
        #expect(!home.exists(folder + "/events.tsv"))
        #expect(!home.exists(folder + "/nested/deep"))
        #expect(home.exists(folder + "/nested/settings.json.beth-backup-20260101-000000"))
    }

    @Test func removesTheFocusPendingFileWithTheFolder() {
        let home = UninstallHome()
        let folder = home.home + "/Library/Application Support/Beth"
        home.write("{}", to: BethSupportPaths(directory: folder).focusPending)
        let outcome = UninstallFileRemover(homeDirectory: home.home).remove(folder)
        #expect(outcome.failures.isEmpty)
        #expect(!home.exists(BethSupportPaths(directory: folder).focusPending))
    }

    @Test func removesEmptiedFolderCompletely() {
        let home = UninstallHome()
        let folder = home.home + "/Library/Caches/" + UninstallHome.bundleIdentifier
        home.write("a", to: folder + "/Cache.db")
        let outcome = UninstallFileRemover(homeDirectory: home.home).remove(folder)
        #expect(outcome == UninstallFileRemover.Outcome())
        #expect(!home.exists(folder))
    }

    @Test func refusesPathsOutsideHome() {
        let home = UninstallHome()
        let outside = UninstallHome()
        home.write("keep", to: outside.home + "/file.txt")
        let remover = UninstallFileRemover(homeDirectory: home.home)
        #expect(remover.remove(outside.home + "/file.txt").failures.count == 1)
        #expect(remover.remove(home.home + "/../" + (outside.home as NSString).lastPathComponent + "/file.txt").failures.count == 1)
        #expect(remover.remove(home.home).failures.count == 1)
        #expect(home.exists(outside.home + "/file.txt"))
        #expect(!UninstallFileRemover(homeDirectory: "/").isInsideHome("/etc/hosts"))
    }

    @Test func doesNotFollowSymbolicLinks() throws {
        let home = UninstallHome()
        let outside = UninstallHome()
        home.write("keep", to: outside.home + "/data/file.txt")
        let folder = home.home + "/Library/Application Support/Beth"
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: folder + "/link", withDestinationPath: outside.home + "/data")
        let outcome = UninstallFileRemover(homeDirectory: home.home).remove(folder)
        #expect(outcome.failures.isEmpty)
        #expect(!home.exists(folder))
        #expect(home.exists(outside.home + "/data/file.txt"))
    }

    @Test func missingPathIsNotAFailure() {
        let home = UninstallHome()
        let outcome = UninstallFileRemover(homeDirectory: home.home).remove(home.home + "/Library/Missing")
        #expect(outcome == UninstallFileRemover.Outcome())
    }
}
