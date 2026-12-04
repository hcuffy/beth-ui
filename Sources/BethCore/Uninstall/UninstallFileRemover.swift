import Foundation

public struct UninstallFileRemover: Sendable {
    public static let backupMarker = ".beth-backup-"

    private let homeDirectory: String

    public init(homeDirectory: String) {
        self.homeDirectory = homeDirectory
    }

    public struct Outcome: Sendable, Equatable {
        public var kept: [String] = []
        public var failures: [String] = []
    }

    public func isInsideHome(_ path: String) -> Bool {
        let home = (homeDirectory as NSString).standardizingPath
        let standardized = (path as NSString).standardizingPath
        guard !home.isEmpty, home != "/" else { return false }
        return standardized.hasPrefix(home + "/") && !standardized.split(separator: "/").contains("..")
    }

    public static func exists(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0
    }

    public func remove(_ path: String) -> Outcome {
        var outcome = Outcome()
        guard isInsideHome(path) else {
            outcome.failures.append("\(path) is outside the home folder.")
            return outcome
        }
        removeRecursively(path, into: &outcome)
        return outcome
    }

    private func removeRecursively(_ path: String, into outcome: inout Outcome) {
        guard Self.exists(path) else { return }
        if (path as NSString).lastPathComponent.contains(Self.backupMarker) {
            outcome.kept.append(path)
            return
        }
        let manager = FileManager.default
        if isRealDirectory(path) {
            let names = ((try? manager.contentsOfDirectory(atPath: path)) ?? []).sorted()
            for name in names { removeRecursively(path + "/" + name, into: &outcome) }
            let remaining = (try? manager.contentsOfDirectory(atPath: path)) ?? []
            guard remaining.isEmpty else { return }
        }
        do {
            try manager.removeItem(atPath: path)
        } catch {
            outcome.failures.append("\(path): \(error.localizedDescription)")
        }
    }

    private func isRealDirectory(_ path: String) -> Bool {
        var info = stat()
        guard lstat(path, &info) == 0 else { return false }
        return (info.st_mode & S_IFMT) == S_IFDIR
    }
}
