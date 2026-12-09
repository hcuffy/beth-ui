import Foundation
import Testing

@testable import BethCore

struct LabelColorDecodingTests {
    @Test func gitLabLabelsDecodeWithAndWithoutDetails() throws {
        let json = """
            [{"iid": 1, "title": "One", "web_url": "https://example.com/g/p/-/issues/1", "created_at": "2026-01-02T03:04:05Z",
              "labels": ["plain", {"name": "detailed", "color": "#FF0000"}]}]
            """
        let issues = try CodeHostJson.decode([GitLabIssue].self, from: Data(json.utf8))
        let item = try #require(issues.first?.workItem(kind: .issue))
        #expect(item.labels == ["plain", "detailed"])
        #expect(item.labelColors == ["detailed": "FF0000"])
        #expect(item.createdAt != .distantPast)
    }

    @Test func badColorsAreDropped() {
        #expect(LabelHex.dictionary([("a", "red"), ("b", nil), ("c", "00ff00")]) == ["c": "00ff00"])
    }
}
