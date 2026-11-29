import Foundation

struct GitLabUser: Decodable {
    var username: String
    var name: String?
}

struct GitLabReferences: Decodable {
    var full: String?
}

struct GitLabPipeline: Decodable {
    var status: String?
}

struct GitLabIssue: Decodable {
    var iid: Int
    var title: String
    var webUrl: String
    var state: String?
    var labels: [String]?
    var description: String?
    var updatedAt: String?
    var references: GitLabReferences?
    var headPipeline: GitLabPipeline?
    var pipeline: GitLabPipeline?
    var draft: Bool?

    func workItem(kind: WorkItemKind) -> WorkItem? {
        guard let url = CodeHostJson.secureUrl(webUrl) else { return nil }
        let marker = kind == .issue ? "#" : "!"
        var item = WorkItem(source: .gitlab, kind: kind, identifier: "\(marker)\(iid)", title: title, url: url)
        item.projectPath = projectPath
        item.state = state ?? ""
        item.labels = labels ?? []
        item.body = CodeHostJson.capped(description)
        item.updatedAt = CodeHostJson.date(updatedAt)
        item.isDraft = draft ?? false
        item.checkStatus = Self.checkStatus(headPipeline?.status ?? pipeline?.status)
        return item
    }

    var projectPath: String? {
        if let full = references?.full, let cut = full.lastIndex(where: { $0 == "#" || $0 == "!" }), cut > full.startIndex {
            return String(full[..<cut])
        }
        guard let path = URL(string: webUrl)?.path else { return nil }
        let trimmed = path.components(separatedBy: "/-/").first ?? path
        let result = trimmed.split(separator: "/").joined(separator: "/")
        return result.isEmpty ? nil : result
    }

    static func checkStatus(_ status: String?) -> CheckStatus? {
        switch status {
        case "created", "waiting_for_resource", "preparing", "pending", "scheduled", "manual": .pending
        case "running": .running
        case "success": .passed
        case "failed": .failed
        case "canceled", "canceling", "skipped": .canceled
        default: nil
        }
    }
}
