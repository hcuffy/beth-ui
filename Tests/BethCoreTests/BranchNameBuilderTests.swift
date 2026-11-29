import Foundation
import Testing

@testable import BethCore

struct BranchNameBuilderTests {
    private func item(identifier: String, title: String, labels: [String] = [], source: TaskSource = .linear) -> WorkItem {
        var item = WorkItem(
            source: source, kind: .issue, identifier: identifier, title: title, url: URL(string: "https://example.com/1") ?? URL(fileURLWithPath: "/")
        )
        item.labels = labels
        return item
    }

    @Test func linearIdentifierIsLowercased() {
        #expect(BranchNameBuilder.branchName(for: item(identifier: "ABC-12", title: "Add the menu")) == "feature/abc-12-add-the-menu")
    }

    @Test func githubHashIsRemoved() {
        #expect(BranchNameBuilder.branchName(for: item(identifier: "#12", title: "Fix it", source: .github)) == "feature/12-fix-it")
        #expect(BranchNameBuilder.branchName(for: item(identifier: "!7", title: "Merge", source: .gitlab)) == "feature/7-merge")
    }

    @Test func bugOrFixLabelsGiveFixType() {
        #expect(BranchNameBuilder.branchName(for: item(identifier: "ABC-1", title: "Crash", labels: ["Bug"])).hasPrefix("fix/"))
        #expect(BranchNameBuilder.branchName(for: item(identifier: "ABC-1", title: "Crash", labels: ["hotFIX"])).hasPrefix("fix/"))
        #expect(BranchNameBuilder.branchName(for: item(identifier: "ABC-1", title: "Crash", labels: ["Improvement"])).hasPrefix("feature/"))
    }

    @Test func unicodeIsFoldedAndSymbolsCollapse() {
        let name = BranchNameBuilder.branchName(for: item(identifier: "ABC-3", title: "Größe  café -- Ünïcode!!  \u{1F600} test"))
        #expect(name == "feature/abc-3-grosse-cafe-unicode-test" || name == "feature/abc-3-gro-e-cafe-unicode-test")
        #expect(GitRefValidator.isValidBranchName(name))
    }

    @Test func emptyTitleLeavesOnlyTheIdentifier() {
        #expect(BranchNameBuilder.branchName(for: item(identifier: "ABC-4", title: "  !!! ")) == "feature/abc-4")
    }

    @Test func emptyEverythingStillValid() {
        let name = BranchNameBuilder.branchName(for: item(identifier: "#", title: ""))
        #expect(GitRefValidator.isValidBranchName(name))
    }

    @Test func longTitleIsCutAtAWordBoundary() {
        let title = String(repeating: "alpha beta gamma ", count: 10)
        let slug = BranchNameBuilder.slug(from: title)
        #expect(slug.count <= 50)
        #expect(!slug.hasSuffix("-"))
        #expect(slug.split(separator: "-").allSatisfy { ["alpha", "beta", "gamma"].contains(String($0)) })
    }

    @Test func singleHugeWordIsHardCut() {
        let slug = BranchNameBuilder.slug(from: String(repeating: "a", count: 200))
        #expect(slug.count == 50)
    }

    @Test func hostileTitlesStayValid() {
        for title in ["--force", "../../etc", "a..b", "x.lock", "@{u}", "name~^:?*[\\"] {
            #expect(GitRefValidator.isValidBranchName(BranchNameBuilder.branchName(for: item(identifier: "-1", title: title))))
        }
    }
}
