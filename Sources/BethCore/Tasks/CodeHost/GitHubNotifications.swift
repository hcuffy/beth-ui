import Foundation

struct GitHubNotificationSubject: Decodable {
    var title: String
    var url: String?
    var type: String
}

struct GitHubNotificationRepository: Decodable {
    var fullName: String
    var htmlUrl: String
}

struct GitHubNotification: Decodable {
    var id: String
    var reason: String
    var updatedAt: String?
    var subject: GitHubNotificationSubject
    var repository: GitHubNotificationRepository

    static let coveredReasons: Set<String> = ["assign", "review_requested"]

    var isCoveredByAssignedItems: Bool { Self.coveredReasons.contains(reason) }

    func workItem() -> WorkItem? {
        guard let location = webLocation, let url = CodeHostJson.secureUrl(location.url) else { return nil }
        var item = WorkItem(source: .github, kind: .notification, identifier: location.identifier, title: subject.title, url: url)
        item.projectPath = repository.fullName
        item.state = reasonText
        item.updatedAt = CodeHostJson.date(updatedAt)
        return item
    }

    var reasonText: String {
        switch reason {
        case "mention", "team_mention": "Mentioned"
        case "author": "Activity on your thread"
        case "comment": "New comment"
        case "ci_activity": "CI activity"
        case "state_change": "State changed"
        case "subscribed": "Subscribed"
        case "security_alert": "Security alert"
        default: reason.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    private var lastSegment: String? {
        guard let text = subject.url, let last = URL(string: text)?.pathComponents.last, last != "/" else { return nil }
        return last
    }

    private var webLocation: (url: String, identifier: String)? {
        let base = repository.htmlUrl.hasSuffix("/") ? String(repository.htmlUrl.dropLast()) : repository.htmlUrl
        let number = lastSegment.flatMap { Int($0) }
        switch (subject.type, lastSegment) {
        case ("PullRequest", _) where number != nil: return ("\(base)/pull/\(number ?? 0)", "#\(number ?? 0)")
        case ("Issue", _) where number != nil: return ("\(base)/issues/\(number ?? 0)", "#\(number ?? 0)")
        case ("Commit", let sha?): return ("\(base)/commit/\(CodeHostPath.segment(sha))", String(sha.prefix(7)))
        case ("Release", _): return ("\(base)/releases", "Release")
        case ("Discussion", _): return ("\(base)/discussions", "Discussion")
        case ("CheckSuite", _): return ("\(base)/actions", "CI")
        default: return (base, subject.type)
        }
    }

    var attentionReason: WorkItemAttentionReason? {
        switch reason {
        case "comment", "mention", "team_mention", "author": .newComment
        case "assign": .newlyAssigned
        default: nil
        }
    }

    var subjectReference: GitHubSubjectReference? {
        guard subject.type == "PullRequest" || subject.type == "Issue", let number = lastSegment.flatMap({ Int($0) }) else { return nil }
        let parts = repository.fullName.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
        return GitHubSubjectReference(owner: String(parts[0]), name: String(parts[1]), number: number)
    }

    func note() -> TaskNote? {
        guard let location = webLocation else { return nil }
        return TaskNote(
            id: "\(GitHubClient.threadPrefix)\(id)", projectPath: repository.fullName, identifier: location.identifier, reason: attentionReason,
            date: CodeHostJson.date(updatedAt), actorName: nil, standalone: isCoveredByAssignedItems ? nil : workItem())
    }

    static func notes(from data: Data) throws(TaskClientError) -> [TaskNote] {
        try CodeHostJson.decode([GitHubNotification].self, from: data).compactMap { $0.note() }
    }
}
