import Foundation

public struct UpdateInstaller: Sendable {
    private let exchange: @Sendable (URL, URL) -> Bool
    private let verifySignature: @Sendable (URL) -> Bool

    public init() {
        self.init(verifySignature: BundleCheck.hasValidSignature)
    }

    init(
        verifySignature: @escaping @Sendable (URL) -> Bool,
        exchange: @escaping @Sendable (URL, URL) -> Bool = { renamex_np($0.path, $1.path, UInt32(RENAME_SWAP)) == 0 }
    ) {
        self.verifySignature = verifySignature
        self.exchange = exchange
    }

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

    public func install(staged update: StagedUpdate, over target: URL, backupDirectory: URL) throws(UpdateError) {
        try Self.preflight(target: target, backupDirectory: backupDirectory)
        let destination = target.resolvingSymlinksInPath()
        let staged = update.app
        guard FileManager.default.fileExists(atPath: staged.path) else { throw .installFailed("The update files are missing.") }
        let incoming = destination.deletingLastPathComponent().appendingPathComponent(".Beth-incoming.app", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: incoming)
            try FileManager.default.moveItem(at: staged, to: incoming)
        } catch {
            try? FileManager.default.removeItem(at: incoming)
            throw .installFailed("The new Beth could not be placed next to the current one. Nothing was changed.")
        }
        do {
            try verify(incoming, matches: update)
        } catch {
            try? FileManager.default.removeItem(at: incoming)
            throw error
        }
        let previous = try swap(incoming, into: destination)
        let backup = backupDirectory.appendingPathComponent(destination.lastPathComponent, isDirectory: true)
        try? FileManager.default.removeItem(at: backup)
        try? FileManager.default.moveItem(at: previous, to: backup)
    }

    private func verify(_ app: URL, matches update: StagedUpdate) throws(UpdateError) {
        guard BundleDigest.hash(of: app) == update.contentHash else {
            throw .installFailed("The downloaded app changed after it was checked. Nothing was changed.")
        }
        guard verifySignature(app) else { throw .installFailed("The downloaded app has no valid signature. Nothing was changed.") }
        try BundleCheck.verify(app: app, version: update.version, bundleIdentifier: update.bundleIdentifier)
    }

    private func swap(_ incoming: URL, into destination: URL) throws(UpdateError) -> URL {
        if exchange(incoming, destination) { return incoming }
        let previous = destination.deletingLastPathComponent().appendingPathComponent(".Beth-previous.app", isDirectory: true)
        do {
            try? FileManager.default.removeItem(at: previous)
            _ = try FileManager.default.replaceItemAt(
                destination, withItemAt: incoming, backupItemName: previous.lastPathComponent, options: .withoutDeletingBackupItem)
        } catch {
            if !FileManager.default.fileExists(atPath: destination.path) {
                try? FileManager.default.moveItem(at: previous, to: destination)
            }
            try? FileManager.default.removeItem(at: incoming)
            throw .installFailed("The new Beth could not be moved into place. The old one was kept.")
        }
        return previous
    }
}
