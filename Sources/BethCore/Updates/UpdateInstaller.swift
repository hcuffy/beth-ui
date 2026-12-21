import Foundation

public struct UpdateInstaller: Sendable {
    public init() {}

    public static func preflight(target: URL, backupDirectory: URL) throws(UpdateError) {
        let destination = target.resolvingSymlinksInPath()
        let parent = destination.deletingLastPathComponent()
        guard destination.pathExtension == "app", !destination.path.contains("/AppTranslocation/") else {
            throw .notWritable("Move Beth to the Applications folder first.")
        }
        let backupPath = backupDirectory.resolvingSymlinksInPath().path + "/"
        guard !(destination.path + "/").hasPrefix(backupPath) else {
            throw .notWritable("This is the previous copy of Beth. Open the one in Applications to update.")
        }
        guard FileManager.default.isWritableFile(atPath: parent.path) else {
            throw .notWritable("The folder \(parent.path) is not writable.")
        }
    }

    public func install(staged: URL, over target: URL, backupDirectory: URL) throws(UpdateError) {
        try Self.preflight(target: target, backupDirectory: backupDirectory)
        let destination = target.resolvingSymlinksInPath()
        guard FileManager.default.fileExists(atPath: staged.path) else { throw .installFailed("The update files are missing.") }
        let backup = backupDirectory.appendingPathComponent(destination.lastPathComponent, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: backup)
            try FileManager.default.moveItem(at: destination, to: backup)
        } catch {
            if !FileManager.default.fileExists(atPath: destination.path) {
                try? FileManager.default.moveItem(at: backup, to: destination)
            }
            throw .installFailed("The current Beth could not be set aside.")
        }
        do {
            try FileManager.default.moveItem(at: staged, to: destination)
        } catch {
            try? FileManager.default.removeItem(at: destination)
            try? FileManager.default.moveItem(at: backup, to: destination)
            throw .installFailed("The new Beth could not be moved into place. The old one was restored.")
        }
    }
}
