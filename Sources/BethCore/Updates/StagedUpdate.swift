import CryptoKit
import Foundation
import Security

public struct StagedUpdate: Sendable, Equatable {
    public let app: URL
    public let version: AppVersion
    public let bundleIdentifier: String
    public let contentHash: String

    init(app: URL, version: AppVersion, bundleIdentifier: String) throws(UpdateError) {
        guard let contentHash = BundleDigest.hash(of: app) else { throw .wrongApp("Its files cannot be read.") }
        self.app = app
        self.version = version
        self.bundleIdentifier = bundleIdentifier
        self.contentHash = contentHash
    }
}

enum BundleCheck {
    static func verify(app: URL, version: AppVersion, bundleIdentifier: String) throws(UpdateError) {
        let infoUrl = app.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: infoUrl),
            let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { throw .wrongApp("Its Info.plist cannot be read.") }
        guard info["CFBundleIdentifier"] as? String == bundleIdentifier else { throw .wrongApp("It has another bundle identifier.") }
        guard UpdateSource.version(in: info) == version else { throw .wrongApp("Its version is not \(version).") }
    }

    static func hasValidSignature(app: URL) -> Bool {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return false }
        let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
        return SecStaticCodeCheckValidity(code, flags, nil) == errSecSuccess
    }
}

enum BundleDigest {
    static func hash(of app: URL) -> String? {
        guard let names = try? FileManager.default.subpathsOfDirectory(atPath: app.path) else { return nil }
        var hasher = SHA256()
        for name in names.sorted() {
            guard let record = record(for: app.path + "/" + name) else { return nil }
            hasher.update(data: Data("\(name)\0\(record)\0".utf8))
        }
        return Digest.hex(hasher.finalize())
    }

    private static func record(for path: String) -> String? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
            let type = attributes[.type] as? FileAttributeType, let permissions = attributes[.posixPermissions] as? Int
        else { return nil }
        let prefix = "\(type.rawValue) \(permissions)"
        switch type {
        case .typeDirectory: return prefix
        case .typeSymbolicLink:
            return (try? FileManager.default.destinationOfSymbolicLink(atPath: path)).map { "\(prefix) \($0)" }
        case .typeRegular:
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe) else { return nil }
            return "\(prefix) \(Digest.hex(SHA256.hash(data: data)))"
        default: return nil
        }
    }
}
