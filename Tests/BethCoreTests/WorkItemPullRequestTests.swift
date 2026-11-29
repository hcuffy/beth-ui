import Foundation
import Testing

@testable import BethCore

struct WorkItemPullRequestTests {
    @Test func onlyPullRequestKindsAreMarkedAsPullRequests() {
        let url = URL(string: "https://example.com/x") ?? URL(fileURLWithPath: "/")
        func kind(_ value: WorkItemKind) -> Bool { WorkItem(source: .github, kind: value, identifier: "#1", title: "T", url: url).isPullRequest }
        #expect(kind(.changeRequest))
        #expect(kind(.reviewRequest))
        #expect(!kind(.issue))
        #expect(!kind(.notification))
    }
}
