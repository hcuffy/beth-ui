import Foundation

public struct SettingsReset {
    public static let launchArgument = "--reset-settings"

    private let domain: String
    private let userDefaults: UserDefaults
    private let backupDirectory: URL

    public init(domain: String, userDefaults: UserDefaults = .standard, paths: BethSupportPaths = BethSupportPaths()) {
        self.domain = domain
        self.userDefaults = userDefaults
        backupDirectory = URL(fileURLWithPath: paths.directory, isDirectory: true)
            .appendingPathComponent("settings-backups", isDirectory: true)
    }

    public static func isRequested(arguments: [String], isOptionHeld: Bool) -> Bool {
        isOptionHeld || arguments.contains(launchArgument)
    }

    @discardableResult
    public func run(now: Date = Date()) throws -> URL? {
        guard let settings = userDefaults.persistentDomain(forName: domain), !settings.isEmpty else { return nil }
        let data = try PropertyListSerialization.data(fromPropertyList: settings, format: .xml, options: 0)
        try FileManager.default.createDirectory(
            at: backupDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let backup = backupDirectory.appendingPathComponent("settings-\(stamp(for: now)).plist")
        try data.write(to: backup, options: .withoutOverwriting)
        userDefaults.removePersistentDomain(forName: domain)
        return backup
    }

    private func stamp(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: date)
    }
}
