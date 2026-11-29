import Foundation

public struct SessionDiscovery: Sendable {
    public static let defaultMaximumAge: TimeInterval = 30 * 24 * 3600

    private let homeDirectory: String
    private let maximumAge: TimeInterval

    public init(homeDirectory: String = NSHomeDirectory(), maximumAge: TimeInterval = SessionDiscovery.defaultMaximumAge) {
        self.homeDirectory = homeDirectory
        self.maximumAge = maximumAge
    }

    public var defaultConfigPath: String { homeDirectory + "/.claude" }

    public func configDirectories() -> [ConfigDirectory] {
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
        let root = config.path + "/projects"
        let folders = (try? FileManager.default.contentsOfDirectory(atPath: root)) ?? []
        var files: [TranscriptFileInfo] = []
        for folder in folders {
            let directory = root + "/" + folder
            let names = (try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? []
            for name in names where name.hasSuffix(".jsonl") && SessionIdentifier.isValid(String(name.dropLast(".jsonl".count))) {
                guard let info = fileInfo(at: directory + "/" + name), now.timeIntervalSince(info.modified) <= maximumAge else { continue }
                files.append(info)
            }
        }
        return files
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
