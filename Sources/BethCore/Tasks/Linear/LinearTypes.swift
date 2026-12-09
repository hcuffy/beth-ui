import Foundation

struct LinearEnvelope<Payload: Decodable>: Decodable {
    var data: Payload?
    var errors: [LinearGraphQLError]?
}

struct LinearGraphQLError: Decodable {
    struct Extensions: Decodable {
        var code: String?
        var type: String?
    }

    var message: String
    var extensions: Extensions?

    var isAuthentication: Bool {
        let marker = (extensions?.code ?? extensions?.type ?? "").lowercased().replacingOccurrences(of: " ", with: "_")
        return marker.contains("authentication") || marker.contains("unauthenticated") || marker == "forbidden"
    }

    var isRateLimit: Bool {
        (extensions?.code ?? extensions?.type ?? "").lowercased().replacingOccurrences(of: " ", with: "").contains("ratelimit")
    }
}

struct LinearViewerData: Decodable {
    struct Viewer: Decodable {
        var id: String
        var name: String?
        var displayName: String?
    }

    var viewer: Viewer
}

struct LinearIssuesData: Decodable {
    struct PageInfo: Decodable {
        var hasNextPage: Bool?
        var endCursor: String?
    }

    struct Connection: Decodable {
        var nodes: [LinearIssueNode]
        var pageInfo: PageInfo?

        var nextCursor: String? {
            guard pageInfo?.hasNextPage == true, let cursor = pageInfo?.endCursor, !cursor.isEmpty else { return nil }
            return cursor
        }
    }

    struct Viewer: Decodable {
        var assignedIssues: Connection
    }

    var viewer: Viewer
}

struct LinearIssueNode: Decodable {
    struct State: Decodable {
        var name: String
        var type: String?
    }

    struct Labels: Decodable {
        struct Label: Decodable {
            var name: String
            var color: String?
        }

        var nodes: [Label]
    }

    struct Team: Decodable {
        var key: String
        var name: String?
    }

    var identifier: String
    var title: String
    var url: String
    var description: String?
    var updatedAt: String?
    var createdAt: String?
    var priorityLabel: String?
    var state: State?
    var labels: Labels?
    var team: Team?
}

struct LinearStatesData: Decodable {
    struct Issue: Decodable {
        struct Team: Decodable {
            struct States: Decodable {
                var nodes: [LinearWorkflowState]
            }

            var states: States
        }

        var id: String
        var team: Team
    }

    var issue: Issue?
}

struct LinearWorkflowState: Decodable {
    var id: String
    var name: String
    var type: String
    var position: Double
}

struct LinearUpdateData: Decodable {
    struct Result: Decodable {
        var success: Bool
    }

    var issueUpdate: Result
}
