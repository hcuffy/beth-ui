import Foundation

struct CustomAccountsDocument: Codable, Equatable {
    static let currentVersion = 1

    var version: Int
    var accounts: [CustomAccount]
}

public struct CustomAccountsStorage: Sendable {
    private let directory: String
    private let filePath: String
    private let confirmedCommandsPath: String

    public init(paths: BethSupportPaths = BethSupportPaths()) {
        directory = paths.directory
        filePath = paths.customAccounts
        confirmedCommandsPath = paths.confirmedCommands
    }

    public func load() throws -> [CustomAccount] {
        guard FileManager.default.fileExists(atPath: filePath) else { return [] }
        guard let data = FileManager.default.contents(atPath: filePath) else { throw CustomAccountsError.unreadableFile }
        guard let document = try? JSONDecoder().decode(CustomAccountsDocument.self, from: data) else {
            throw CustomAccountsError.unreadableFile
        }
        guard document.version <= CustomAccountsDocument.currentVersion else {
            throw CustomAccountsError.unsupportedVersion(document.version)
        }
        return document.accounts
    }

    public func loadConfirmedCommands() -> Set<String> {
        guard let data = FileManager.default.contents(atPath: confirmedCommandsPath),
            let hashes = try? JSONDecoder().decode([String].self, from: data)
        else { return [] }
        return Set(hashes)
    }

    public func saveConfirmedCommands(_ hashes: Set<String>) throws {
        let manager = FileManager.default
        if !manager.fileExists(atPath: directory) {
            try manager.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        let data = try JSONEncoder().encode(hashes.sorted())
        try data.write(to: URL(fileURLWithPath: confirmedCommandsPath), options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: confirmedCommandsPath)
    }

    public func save(_ accounts: [CustomAccount]) throws {
        for account in accounts {
            if let field = CustomSecretPolicy.plainViolation(in: account) {
                throw CustomAccountsError.secretInPlainText(account: account.name, field: field)
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data: Data
        do {
            data = try encoder.encode(CustomAccountsDocument(version: CustomAccountsDocument.currentVersion, accounts: accounts))
        } catch {
            throw CustomAccountsError.writeFailed("\(error)")
        }
        let manager = FileManager.default
        let temporaryPath = filePath + ".tmp"
        do {
            if !manager.fileExists(atPath: directory) {
                try manager.createDirectory(
                    atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            }
            try? manager.removeItem(atPath: temporaryPath)
            guard manager.createFile(atPath: temporaryPath, contents: data, attributes: [.posixPermissions: 0o600]) else {
                throw CustomAccountsError.writeFailed("Could not create the temporary file.")
            }
            guard rename(temporaryPath, filePath) == 0 else {
                throw CustomAccountsError.writeFailed(String(cString: strerror(errno)))
            }
        } catch let error as CustomAccountsError {
            try? manager.removeItem(atPath: temporaryPath)
            throw error
        } catch {
            try? manager.removeItem(atPath: temporaryPath)
            throw CustomAccountsError.writeFailed("\(error)")
        }
    }
}
