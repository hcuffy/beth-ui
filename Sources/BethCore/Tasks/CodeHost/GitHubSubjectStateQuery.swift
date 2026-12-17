import Foundation

struct GitHubSubjectReference: Equatable {
    var owner: String
    var name: String
    var number: Int
}

enum GitHubSubjectStateQuery {
    static let maximumSubjects = 50

    private struct Answer: Decodable {
        var data: [String: Repository?]?
    }

    private struct Repository: Decodable {
        var issueOrPullRequest: Subject?
    }

    private struct Subject: Decodable {
        var state: String?
    }

    static func body(for references: [GitHubSubjectReference]) throws(TaskClientError) -> Data {
        var declarations: [String] = []
        var fields: [String] = []
        var variables: [String: Any] = [:]
        for (index, reference) in references.prefix(maximumSubjects).enumerated() {
            declarations += ["$owner\(index): String!", "$name\(index): String!", "$number\(index): Int!"]
            fields.append(
                "s\(index): repository(owner: $owner\(index), name: $name\(index)) "
                    + "{ issueOrPullRequest(number: $number\(index)) { ... on Issue { state } ... on PullRequest { state } } }")
            variables["owner\(index)"] = reference.owner
            variables["name\(index)"] = reference.name
            variables["number\(index)"] = reference.number
        }
        let query = "query(\(declarations.joined(separator: ", "))) { \(fields.joined(separator: " ")) }"
        let payload: [String: Any] = ["query": query, "variables": variables]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]) else {
            throw .remote(message: "The request is invalid.")
        }
        return data
    }

    static func closedIndexes(from data: Data) throws(TaskClientError) -> Set<Int> {
        let answer = try CodeHostJson.decode(Answer.self, from: data)
        guard let content = answer.data else { throw .remote(message: "GitHub rejected the state query.") }
        var closed = Set<Int>()
        for (key, repository) in content {
            guard key.hasPrefix("s"), let index = Int(key.dropFirst()), let state = repository?.issueOrPullRequest?.state else { continue }
            if state == "CLOSED" || state == "MERGED" { closed.insert(index) }
        }
        return closed
    }
}
