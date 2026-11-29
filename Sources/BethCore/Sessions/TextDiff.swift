import Foundation

enum TextDiff {
    static let contextLines = 2

    static func render(before: String, after: String) -> String {
        let oldLines = before.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let newLines = after.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let difference = newLines.difference(from: oldLines)
        var removed = Set<Int>()
        var inserted = Set<Int>()
        for change in difference {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        var rows: [(marker: String, text: String)] = []
        var oldIndex = 0
        var newIndex = 0
        while oldIndex < oldLines.count || newIndex < newLines.count {
            if removed.contains(oldIndex), oldIndex < oldLines.count {
                rows.append(("-", oldLines[oldIndex]))
                oldIndex += 1
            } else if inserted.contains(newIndex), newIndex < newLines.count {
                rows.append(("+", newLines[newIndex]))
                newIndex += 1
            } else {
                rows.append((" ", newIndex < newLines.count ? newLines[newIndex] : ""))
                oldIndex += 1
                newIndex += 1
            }
        }
        let changed = rows.indices.filter { rows[$0].marker != " " }
        guard !changed.isEmpty else { return "No changes." }
        let visible = rows.indices.filter { index in changed.contains { abs($0 - index) <= contextLines } }
        var lines: [String] = []
        var previous = -1
        for index in visible {
            if previous >= 0, index > previous + 1 { lines.append("  …") }
            lines.append("\(rows[index].marker) \(rows[index].text)")
            previous = index
        }
        return lines.joined(separator: "\n")
    }
}
