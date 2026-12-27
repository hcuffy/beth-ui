import CryptoKit
import Foundation

struct RepositoryHook: Sendable, Equatable {
    let name: String
    let contentHash: String
}

struct RepositoryHooksLocation {
    let repositoryPath: String
    let commonDirectory: String
    let configured: GitConfigEntry?

    private static let userScopes: Set<String> = ["global", "system"]

    var directory: String? {
        guard let configured else { return commonDirectory + "/hooks" }
        let value = configured.value
        guard value.hasPrefix("/") else { return repositoryPath + "/" + value }
        let isOutside = !(value + "/").hasPrefix(repositoryPath + "/")
        return Self.userScopes.contains(configured.scope) && isOutside ? nil : value
    }

    func executableHooks() throws(GitReadError) -> [RepositoryHook] {
        guard let directory else { return [] }
        var hooks: [RepositoryHook] = []
        for name in try Self.names(in: directory) where !name.hasSuffix(".sample") {
            if let hook = try Self.hook(named: name, in: directory) { hooks.append(hook) }
        }
        return hooks
    }

    private static func names(in directory: String) throws(GitReadError) -> [String] {
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: directory, isDirectory: &isDirectory), !isDirectory.boolValue { return [] }
        do {
            return try FileManager.default.contentsOfDirectory(atPath: directory).sorted()
        } catch CocoaError.fileReadNoSuchFile {
            return []
        } catch {
            throw .commandFailed("The hooks folder cannot be read, so Beth cannot check it: \(directory)")
        }
    }

    private static func hook(named name: String, in directory: String) throws(GitReadError) -> RepositoryHook? {
        guard let path = try resolved(directory + "/" + name) else { return nil }
        let url = URL(fileURLWithPath: path)
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path) else {
            throw .commandFailed("A hook cannot be read, so Beth cannot check it: \(path)")
        }
        guard attributes[.type] as? FileAttributeType == .typeRegular,
            let permissions = attributes[.posixPermissions] as? Int, permissions & 0o111 != 0
        else { return nil }
        guard let contents = try? Data(contentsOf: url, options: .mappedIfSafe) else {
            throw .commandFailed("A hook cannot be read, so Beth cannot check it: \(url.path)")
        }
        return RepositoryHook(name: name, contentHash: Digest.hex(SHA256.hash(data: contents)))
    }

    private static func resolved(_ path: String) throws(GitReadError) -> String? {
        guard let resolved = realpath(path, nil) else {
            if errno == ENOENT || errno == ENOTDIR { return nil }
            throw .commandFailed("A hook cannot be followed, so Beth cannot check it: \(path)")
        }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}
