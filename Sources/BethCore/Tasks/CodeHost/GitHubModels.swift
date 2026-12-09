import Foundation

struct GitHubUser: Decodable {
    var login: String
    var name: String?
}

struct GitHubLabel: Decodable {
    var name: String
    var color: String?
}

struct GitHubPullRequestMarker: Decodable {}

struct GitHubIssue: Decodable {
    var number: Int
    var title: String
    var htmlUrl: String
    var repositoryUrl: String?
    var state: String?
    var labels: [GitHubLabel]?
    var body: String?
    var updatedAt: String?
    var createdAt: String?
    var pullRequest: GitHubPullRequestMarker?

    func workItem(kind: WorkItemKind) -> WorkItem? {
        guard let url = CodeHostJson.secureUrl(htmlUrl) else { return nil }
        var item = WorkItem(source: .github, kind: kind, identifier: "#\(number)", title: title, url: url)
        item.projectPath = projectPath
        item.state = state ?? ""
        item.labels = (labels ?? []).map(\.name)
        item.labelColors = LabelHex.dictionary((labels ?? []).map { ($0.name, $0.color) })
        item.createdAt = CodeHostJson.date(createdAt)
        item.body = CodeHostJson.capped(body)
        item.updatedAt = CodeHostJson.date(updatedAt)
        return item
    }

    var projectPath: String? {
        if let repositoryUrl, let components = URL(string: repositoryUrl)?.pathComponents,
            let index = components.lastIndex(of: "repos"), components.count >= index + 3
        {
            return components[(index + 1)...].joined(separator: "/")
        }
        guard let components = URL(string: htmlUrl)?.pathComponents.filter({ $0 != "/" }), components.count >= 2 else { return nil }
        return components.prefix(2).joined(separator: "/")
    }
}
