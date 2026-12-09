import Foundation

enum PagingFixtures {
    static func githubIssues(_ numbers: [Int]) -> String {
        let rows = numbers.map {
            """
            {"number":\($0),"title":"Issue \($0)","html_url":"https://github.com/example/app/issues/\($0)",
             "repository_url":"https://api.github.com/repos/example/app","state":"open","labels":[],"body":null,
             "updated_at":"2026-01-02T03:04:05Z"}
            """
        }
        return "[" + rows.joined(separator: ",") + "]"
    }

    static func githubLink(next page: Int) -> [String: String] {
        [
            "link":
                "<https://api.github.com/issues?filter=assigned&state=open&per_page=50&page=\(page)>; rel=\"next\", <https://api.github.com/issues?page=9>; rel=\"last\""
        ]
    }

    static func pullRequestNode(_ number: Int) -> String {
        """
        {"number":\(number),"title":"Pull \(number)","url":"https://github.com/example/app/pull/\(number)","isDraft":false,"state":"OPEN",
         "updatedAt":"2026-01-03T03:04:05Z","body":"","repository":{"nameWithOwner":"example/app"},"labels":{"nodes":[]},
         "reviewDecision":null,"approvals":{"totalCount":0},"commits":{"nodes":[]}}
        """
    }

    static func githubGraphQl(assigned: [Int], assignedNext: String? = nil, reviews: [Int]? = nil, reviewsNext: String? = nil) -> String {
        func search(_ numbers: [Int], _ next: String?) -> String {
            let info = next.map { #"{"hasNextPage":true,"endCursor":"\#($0)"}"# } ?? #"{"hasNextPage":false,"endCursor":null}"#
            return #"{"nodes":[\#(numbers.map(pullRequestNode).joined(separator: ","))],"pageInfo":\#(info)}"#
        }
        var fields = [#""assigned":\#(search(assigned, assignedNext))"#]
        if let reviews { fields.append(#""reviews":\#(search(reviews, reviewsNext))"#) }
        return #"{"data":{\#(fields.joined(separator: ","))}}"#
    }

    static func gitlabIssues(_ numbers: [Int]) -> String {
        let rows = numbers.map {
            """
            {"iid":\($0),"title":"Issue \($0)","web_url":"https://gitlab.example.com/group/repo/-/issues/\($0)","state":"opened",
             "labels":[],"description":"","updated_at":"2026-02-01T10:00:00Z","references":{"full":"group/repo#\($0)"}}
            """
        }
        return "[" + rows.joined(separator: ",") + "]"
    }

    static func linearIssues(_ numbers: [Int], next: String? = nil) -> String {
        let rows = numbers.map {
            """
            {"identifier":"ABC-\($0)","title":"Issue \($0)","url":"https://linear.app/example/issue/ABC-\($0)","description":null,
             "updatedAt":"2026-03-01T09:00:00.000Z","state":{"name":"Todo","type":"unstarted"},"labels":{"nodes":[]},
             "team":{"key":"ABC","name":"Example Team"}}
            """
        }
        let info = next.map { #"{"hasNextPage":true,"endCursor":"\#($0)"}"# } ?? #"{"hasNextPage":false,"endCursor":null}"#
        return #"{"data":{"viewer":{"assignedIssues":{"nodes":[\#(rows.joined(separator: ","))],"pageInfo":\#(info)}}}}"#
    }
}
