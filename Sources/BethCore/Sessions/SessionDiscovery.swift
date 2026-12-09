import Foundation

public struct TranscriptListing: Sendable, Equatable {
    public var files: [TranscriptFileInfo] = []
    public var stalePaths: [String] = []
}

public struct SessionDiscovery: Sendable {
    public static let defaultMaximumAge: TimeInterval = 30 * 24 * 3600

    public static let configDirectoryVariable = "CLAUDE_CONFIG_DIR"

    private static let configMarkers = ["projects", "plugins", "settings.json", ".claude.json"]

    private let homeDirectory: String
    private let maximumAge: TimeInterval
    private let environment: [String: String]

    public init(
        homeDirectory: String = NSHomeDirectory(), maximumAge: TimeInterval = SessionDiscovery.defaultMaximumAge,
        environment: [String: String]? = nil
    ) {
        self.homeDirectory = homeDirectory
        self.maximumAge = maximumAge
        self.environment = environment ?? (homeDirectory == NSHomeDirectory() ? ProcessInfo.processInfo.environment : [:])
    }

    public var defaultConfigPath: String { homeDirectory + "/.claude" }

    public func configDirectories(runningConfigPaths: [String] = []) -> [ConfigDirectory] {
        var directories = homeConfigDirectories()
        var seen = Set(directories.map(\.path))
        let trusted = [environment[Self.configDirectoryVariable]].compactMap { $0 }.map { (path: $0, isReadOnly: false) }
        let observed = runningConfigPaths.sorted().map { (path: $0, isReadOnly: true) }
        for candidate in trusted + observed {
            guard var directory = additionalConfigDirectory(candidate.path), seen.insert(directory.path).inserted else { continue }
            directory.isReadOnly = candidate.isReadOnly
            directories.append(directory)
        }
        return directories
    }

    private func additionalConfigDirectory(_ candidate: String) -> ConfigDirectory? {
        let trimmed = ProcessListParser.trimmedTrailingSlash(candidate.trimmingCharacters(in: .whitespaces))
        guard trimmed.hasPrefix("/") else { return nil }
        let path = URL(fileURLWithPath: trimmed).standardized.path
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue,
            Self.configMarkers.contains(where: { FileManager.default.fileExists(atPath: path + "/" + $0) })
        else { return nil }
        let name = (path as NSString).lastPathComponent
        let isDefault = path == defaultConfigPath
        let stripped = name.hasPrefix(".claude-") ? String(name.dropFirst(".claude-".count)) : String(name.drop { $0 == "." })
        return ConfigDirectory(path: path, label: isDefault ? "default" : (stripped.isEmpty ? name : stripped), isDefault: isDefault)
    }

    private func homeConfigDirectories() -> [ConfigDirectory] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: homeDirectory)) ?? []
        return names.filter { $0 == ".claude" || $0.hasPrefix(".claude-") }.sorted().compactMap { name in
            let path = homeDirectory + "/" + name
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else { return nil }
            let isDefault = name == ".claude"
            let suffix = String(name.dropFirst(".claude-".count))
            return ConfigDirectory(path: path, label: isDefault ? "default" : (suffix.isEmpty ? name : suffix), isDefault: isDefault)
        }
    }

    public func transcriptFiles(in config: ConfigDirectory, now: Date) -> [TranscriptFileInfo] {
        transcriptListing(in: config, now: now, skipping: []).files
    }

    public func transcriptListing(in config: ConfigDirectory, now: Date, skipping stalePaths: Set<String>) -> TranscriptListing {
        let root = config.path + "/projects"
        let folders = (try? FileManager.default.contentsOfDirectory(atPath: root)) ?? []
        var listing = TranscriptListing()
        for folder in folders {
            let directory = root + "/" + folder
            let names = (try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? []
            for name in names where name.hasSuffix(".jsonl") && SessionIdentifier.isValid(String(name.dropLast(".jsonl".count))) {
                let path = directory + "/" + name
                guard !stalePaths.contains(path), let info = fileInfo(at: path) else { continue }
                guard now.timeIntervalSince(info.modified) <= maximumAge else {
                    listing.stalePaths.append(path)
                    continue
                }
                listing.files.append(info)
            }
        }
        return listing
    }

    public func projectsDirectories() -> [String] {
        configDirectories().map { $0.path + "/projects" }
    }

    private func fileInfo(at path: String) -> TranscriptFileInfo? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
            (attributes[.type] as? FileAttributeType) == .typeRegular,
            let modified = attributes[.modificationDate] as? Date
        else { return nil }
        let size = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
        let inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
        return TranscriptFileInfo(path: path, inode: inode, size: size, modified: modified)
    }
}
