import Foundation

public struct UpdateSource: Sendable {
    public static let repositoryKey = "BethUpdateRepository"
    public static let publicKeyKey = "BethUpdatePublicKey"
    public static let releaseLabelKey = "BethReleaseLabel"

    public let repository: String?
    public let publicKey: Data?
    public let currentVersion: AppVersion?
    public let bundleIdentifier: String?
    public let bundleUrl: URL

    public init(repository: String?, publicKey: Data?, currentVersion: AppVersion?, bundleIdentifier: String?, bundleUrl: URL) {
        self.repository = repository.flatMap(Self.validRepository)
        self.publicKey = publicKey
        self.currentVersion = currentVersion
        self.bundleIdentifier = bundleIdentifier
        self.bundleUrl = bundleUrl
    }

    public static func running(bundle: Bundle = .main) -> UpdateSource {
        let info = bundle.infoDictionary ?? [:]
        let publicKeyText = (info[publicKeyKey] as? String) ?? ""
        return UpdateSource(
            repository: info[repositoryKey] as? String,
            publicKey: Data(base64Encoded: publicKeyText.trimmingCharacters(in: .whitespacesAndNewlines)),
            currentVersion: version(in: info),
            bundleIdentifier: bundle.bundleIdentifier,
            bundleUrl: bundle.bundleURL
        )
    }

    public var isAppBundle: Bool { bundleUrl.pathExtension == "app" }

    public var canCheck: Bool { repository != nil && currentVersion != nil && isAppBundle }

    public var canInstall: Bool { canCheck && publicKey?.count == 32 }

    public var releasesUrl: URL? {
        repository.flatMap { URL(string: "https://api.github.com/repos/\($0)/releases?per_page=30") }
    }

    public var unavailableReason: String? {
        if !isAppBundle { return "Updates work only in the installed Beth app, not in a development run." }
        if currentVersion == nil || repository == nil { return "This build does not say where its updates come from." }
        return nil
    }

    public static func version(in info: [String: Any]) -> AppVersion? {
        let label = (info[releaseLabelKey] as? String).flatMap(AppVersion.init)
        return label ?? (info["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init)
    }

    private static func validRepository(_ text: String) -> String? {
        let parts = text.split(separator: "/", omittingEmptySubsequences: false)
        let allowed = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-")
        guard parts.count == 2, parts.allSatisfy({ !$0.isEmpty && $0.count <= 100 && $0.allSatisfy(allowed.contains) }),
            !parts.contains(where: { $0 == "." || $0 == ".." })
        else { return nil }
        return text
    }
}
