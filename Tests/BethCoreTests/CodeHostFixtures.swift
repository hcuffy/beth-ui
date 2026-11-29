import BethCore
import Foundation
import Synchronization

final class RecordingTaskTransport: TaskHttpTransport {
    private let requests = Mutex<[URLRequest]>([])
    private let handler: @Sendable (URLRequest) -> TaskHttpResponse

    init(handler: @escaping @Sendable (URLRequest) -> TaskHttpResponse) {
        self.handler = handler
    }

    var recorded: [URLRequest] { requests.withLock { $0 } }

    func send(_ request: URLRequest) async throws(TaskClientError) -> TaskHttpResponse {
        requests.withLock { $0.append(request) }
        return handler(request)
    }
}

func jsonResponse(_ text: String, status: Int = 200, headers: [String: String] = [:]) -> TaskHttpResponse {
    TaskHttpResponse(status: status, headers: headers, body: Data(text.utf8))
}

enum CodeHostFixtures {
    static let githubUser = #"{"login":"octo","name":"Octo Cat"}"#

    static let githubIssues = """
        [
          {"number":12,"title":"Fix login","html_url":"https://github.com/example/app/issues/12",
           "repository_url":"https://api.github.com/repos/example/app","state":"open",
           "labels":[{"name":"bug"}],"body":"Body text","updated_at":"2026-01-02T03:04:05Z"},
          {"number":7,"title":"Add feature","html_url":"https://github.com/example/app/pull/7",
           "repository_url":"https://api.github.com/repos/example/app","state":"open","labels":[],
           "body":null,"updated_at":"2026-01-03T03:04:05Z","pull_request":{"url":"https://api.github.com/repos/example/app/pulls/7"}}
        ]
        """

    static let githubGraphQl = """
        {"data":{
          "assigned":{"nodes":[
            {"number":7,"title":"Add feature","url":"https://github.com/example/app/pull/7","isDraft":false,"state":"OPEN",
             "updatedAt":"2026-01-03T03:04:05Z","body":"PR body","repository":{"nameWithOwner":"example/app"},
             "labels":{"nodes":[{"name":"feature"}]},"reviewDecision":"APPROVED","approvals":{"totalCount":2},
             "commits":{"nodes":[{"commit":{"statusCheckRollup":{"state":"FAILURE"}}}]}},
            {"number":8,"title":"Work in progress","url":"https://github.com/example/app/pull/8","isDraft":true,"state":"OPEN",
             "updatedAt":"2026-01-03T04:04:05Z","body":null,"repository":{"nameWithOwner":"example/app"},
             "labels":{"nodes":[]},"reviewDecision":null,"approvals":{"totalCount":0},
             "commits":{"nodes":[{"commit":{"statusCheckRollup":null}}]}},
            {}
          ]},
          "reviews":{"nodes":[
            {"number":9,"title":"Review me","url":"https://github.com/example/lib/pull/9","isDraft":false,"state":"OPEN",
             "updatedAt":"2026-01-04T03:04:05Z","body":"","repository":{"nameWithOwner":"example/lib"},
             "labels":{"nodes":[]},"reviewDecision":"CHANGES_REQUESTED","approvals":{"totalCount":0},
             "commits":{"nodes":[{"commit":{"statusCheckRollup":{"state":"PENDING"}}}]}},
            {"number":7,"title":"Add feature","url":"https://github.com/example/app/pull/7","isDraft":false,"state":"OPEN",
             "updatedAt":"2026-01-03T03:04:05Z","body":"","repository":{"nameWithOwner":"example/app"},
             "labels":{"nodes":[]},"reviewDecision":"REVIEW_REQUIRED","approvals":{"totalCount":0},
             "commits":{"nodes":[]}}
          ]}
        }}
        """

    static let githubNotifications = """
        [
          {"id":"1","reason":"mention","updated_at":"2026-02-03T04:05:06Z",
           "subject":{"title":"Discuss caching","url":"https://api.github.com/repos/example/app/issues/31","type":"Issue"},
           "repository":{"full_name":"example/app","html_url":"https://github.com/example/app"}},
          {"id":"2","reason":"review_requested","updated_at":"2026-02-03T04:05:07Z",
           "subject":{"title":"Already in review requests","url":"https://api.github.com/repos/example/app/pulls/9","type":"PullRequest"},
           "repository":{"full_name":"example/app","html_url":"https://github.com/example/app"}},
          {"id":"3","reason":"ci_activity","updated_at":"2026-02-03T04:05:08Z",
           "subject":{"title":"Build failed","url":"https://api.github.com/repos/example/app/check-suites/55","type":"CheckSuite"},
           "repository":{"full_name":"example/app","html_url":"https://github.com/example/app"}},
          {"id":"4","reason":"comment","updated_at":"2026-02-03T04:05:09Z",
           "subject":{"title":"Fix the build","url":"https://api.github.com/repos/example/app/pulls/44","type":"PullRequest"},
           "repository":{"full_name":"example/app","html_url":"http://github.com/example/app"}},
          {"id":"5","reason":"subscribed","updated_at":"2026-02-03T04:05:10Z",
           "subject":{"title":"Tidy up","url":"https://api.github.com/repos/example/app/commits/abcdef1234567","type":"Commit"},
           "repository":{"full_name":"example/app","html_url":"https://github.com/example/app"}},
          {"id":"6","reason":"comment","updated_at":"2026-02-03T04:05:11Z",
           "subject":{"title":"Add feature","url":"https://api.github.com/repos/example/app/pulls/7","type":"PullRequest"},
           "repository":{"full_name":"example/app","html_url":"https://github.com/example/app"}}
        ]
        """

    static let githubGraphQlErrors = #"{"errors":[{"message":"secret server text test-token"}]}"#

    static let gitlabUser = #"{"username":"tester","name":"Test User"}"#

    static let gitlabIssues = """
        [{"iid":5,"title":"Broken page","web_url":"https://gitlab.example.com/group/sub/repo/-/issues/5",
          "state":"opened","labels":["bug","ui"],"description":"Text","updated_at":"2026-02-01T10:00:00.123Z",
          "references":{"full":"group/sub/repo#5"}}]
        """

    static let gitlabAssignedRequests = """
        [{"iid":3,"title":"Change it","web_url":"https://gitlab.example.com/group/sub/repo/-/merge_requests/3",
          "state":"opened","labels":[],"updated_at":"2026-02-02T10:00:00Z",
          "references":{"full":"group/sub/repo!3"},"head_pipeline":{"status":"success"},"draft":true}]
        """

    static let gitlabReviewRequests = """
        [{"iid":4,"title":"Look at it","web_url":"https://gitlab.example.com/other/tool/-/merge_requests/4",
          "state":"opened","labels":[],"updated_at":"2026-02-03T10:00:00Z","pipeline":{"status":"running"}}]
        """
}
