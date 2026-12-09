import Foundation

public enum ProjectNameLabels {
    public static func parentLabels(for repositories: [GitRepository]) -> [String: String] {
        let groups = Dictionary(grouping: repositories, by: { $0.name.lowercased() }).values.filter { $0.count > 1 }
        var labels: [String: String] = [:]
        for group in groups {
            let components = group.map { (path: $0.path, parents: parentComponents(of: $0.path)) }
            let longest = components.map(\.parents.count).max() ?? 0
            var length = 1
            while length < longest, Set(components.map { suffix($0.parents, length) }).count < components.count {
                length += 1
            }
            for entry in components {
                let label = suffix(entry.parents, length)
                if !label.isEmpty { labels[entry.path] = label }
            }
        }
        return labels
    }

    private static func parentComponents(of path: String) -> [String] {
        Array(URL(fileURLWithPath: path).deletingLastPathComponent().pathComponents.filter { $0 != "/" })
    }

    private static func suffix(_ components: [String], _ length: Int) -> String {
        components.suffix(length).joined(separator: "/")
    }
}
