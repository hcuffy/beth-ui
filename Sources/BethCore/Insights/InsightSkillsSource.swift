import Foundation

struct InsightSkillsSource: InsightSource {
    static let maximumDepth = 3
    static let maximumDirectories = 5000
    static let skippedFolders: Set<String> = ["node_modules", ".build", "DerivedData", "Pods", "build"]

    let claudeFolders: @Sendable () -> [String]

    func isEnabled(in selection: InsightSourceSelection) -> Bool { selection.skills }

    func collect(context: InsightScanContext) async -> InsightSourceOutput {
        let fileSystem = context.fileSystem
        var directories = claudeFolders().map { $0 + "/skills" }
        var visited = 0
        for root in context.request.roots {
            var level = [root]
            for depth in 0...Self.maximumDepth {
                var next: [String] = []
                for directory in level {
                    guard !Task.isCancelled, visited < Self.maximumDirectories else { break }
                    visited += 1
                    for name in fileSystem.list(directory: directory).allowedNames where !Self.skippedFolders.contains(name) {
                        let child = directory + "/" + name
                        guard fileSystem.isDirectory(at: child) else { continue }
                        if name == "skills" { directories.append(child) } else if depth < Self.maximumDepth { next.append(child) }
                    }
                }
                level = next
            }
        }
        var skills: [InsightSkillInfo] = []
        var seen: Set<String> = []
        for directory in directories where seen.insert(directory).inserted {
            for name in fileSystem.list(directory: directory).allowedNames {
                guard !Task.isCancelled else { break }
                let path = directory + "/" + name + "/SKILL.md"
                guard let data = fileSystem.readFile(at: path), let text = String(data: data, encoding: .utf8) else { continue }
                let frontmatter = PluginFrontmatter.parse(text)
                var skill = InsightSkillInfo(name: frontmatter["name"] ?? name, description: frontmatter["description"] ?? "", path: path)
                skill.modifiedAt = fileSystem.modificationDate(at: path)
                skills.append(skill)
            }
        }
        return InsightSourceOutput(skills: skills)
    }
}
