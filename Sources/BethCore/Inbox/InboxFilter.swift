import Foundation

public enum InboxFilter {
    public static func filtered(_ entries: [InboxEntry], matching query: String) -> [InboxEntry] {
        let terms = query.split(whereSeparator: \.isWhitespace).map { fold(String($0)) }
        guard !terms.isEmpty else { return entries }
        return entries.filter { entry in
            let haystack = fold(searchText(of: entry))
            return terms.allSatisfy { haystack.contains($0) }
        }
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static func searchText(of entry: InboxEntry) -> String {
        let group = InboxGroup(reason: entry.reason).title
        switch entry.content {
        case .agent(let snapshot):
            return [group, snapshot.title, snapshot.projectName, snapshot.branch].joined(separator: "\n")
        case .workItem(let item):
            return ([group, item.source.displayName, item.identifier, item.title, item.projectPath ?? "", item.state] + item.labels)
                .joined(separator: "\n")
        case .slack(let item):
            return [group, item.senderName, item.place, item.text].joined(separator: "\n")
        case .localTask(let task):
            return [group, task.origin.title, task.title, task.note ?? ""].joined(separator: "\n")
        case .focusPending(let pending):
            return [group, pending.senderDisplayName].joined(separator: "\n")
        }
    }
}
