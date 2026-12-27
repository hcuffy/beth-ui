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

    func executableHooks() -> [RepositoryHook] {
        guard let directory, let names = try? FileManager.default.contentsOfDirectory(atPath: directory) else { return [] }
        return names.filter { !$0.hasSuffix(".sample") }.sorted().compactMap { Self.hook(named: $0, in: directory) }
    }

    private static func hook(named name: String, in directory: String) -> RepositoryHook? {
        let url = URL(fileURLWithPath: directory).appendingPathComponent(name).resolvingSymlinksInPath()
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
            attributes[.type] as? FileAttributeType == .typeRegular,
            let permissions = attributes[.posixPermissions] as? Int, permissions & 0o111 != 0
        else { return nil }
        let contents = try? Data(contentsOf: url, options: .mappedIfSafe)
        let hash = contents.map { Digest.hex(SHA256.hash(data: $0)) } ?? "unreadable"
        return RepositoryHook(name: name, contentHash: hash)
    }
}
