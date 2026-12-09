import Foundation
import Testing

@testable import BethCore

struct BranchNameTemplateValidationTests {
    private func item(identifier: String = "ABC-12", title: String, labels: [String] = []) -> WorkItem {
        var item = WorkItem(
            source: .linear, kind: .issue, identifier: identifier, title: title,
            url: URL(string: "https://example.com/1") ?? URL(fileURLWithPath: "/")
        )
        item.labels = labels
        return item
    }

    @Test func theDefaultTemplateKeepsTodaysOutput() {
        let cases: [(String, String, String)] = [
            ("ABC-12", "Add the menu", "feature/abc-12-add-the-menu"),
            ("ABC-4", "  !!! ", "feature/abc-4"),
            ("#", "", "feature/work-item"),
            ("", "Add export", "feature/add-export"),
        ]
        for (identifier, title, expected) in cases {
            let name = BranchNameBuilder.branchName(for: item(identifier: identifier, title: title))
            #expect(name == expected)
            #expect(name == BranchNameBuilder.branchName(for: item(identifier: identifier, title: title), template: BranchNameTemplate.defaultValue))
        }
    }

    @Test func aCustomTemplateIsFilled() {
        let task = item(title: "Add the menu", labels: ["bug"])
        #expect(BranchNameBuilder.branchName(for: task, template: "{id}/{slug}") == "abc-12/add-the-menu")
        #expect(BranchNameBuilder.branchName(for: task, template: "users/jo/{type}-{id}") == "users/jo/fix-abc-12")
        #expect(BranchNameBuilder.branchName(for: task, template: "{slug}") == "add-the-menu")
    }

    @Test func emptyPartsDoNotLeaveStraySeparators() {
        #expect(BranchNameBuilder.branchName(for: item(identifier: "#", title: "Add"), template: "{type}/{id}-{slug}") == "feature/add")
        #expect(BranchNameBuilder.branchName(for: item(title: "!!!"), template: "{type}/{slug}/{id}") == "feature/abc-12")
    }

    @Test func nonLatinTitlesKeepTheirLetters() {
        let name = BranchNameBuilder.branchName(for: item(title: "新機能の追加"))
        #expect(name == "feature/abc-12-新機能の追加")
        #expect(GitRefValidator.isValidBranchName(name))
        #expect(BranchNameBuilder.slug(from: "Добавить экспорт") == "добавить-экспорт")
        #expect(BranchNameBuilder.slug(from: "Größe café Ærø") == "grosse-cafe-aero")
    }

    @Test func titleWithOnlySymbolsFallsBack() {
        #expect(BranchNameBuilder.branchName(for: item(identifier: "", title: "\u{1F600}!!")) == "feature/work-item")
    }

    @Test func slugsAreCappedByCharactersAndBytes() {
        #expect(BranchNameBuilder.slug(from: String(repeating: "漢", count: 200)).count == 33)
        #expect(BranchNameBuilder.slug(from: String(repeating: "漢", count: 200)).utf8.count <= BranchNameBuilder.slugByteLimit)
        #expect(BranchNameBuilder.slug(from: String(repeating: "a", count: 200)).count == BranchNameBuilder.slugLimit)
    }

    @Test func validTemplatesPass() throws {
        for template in ["{type}/{id}-{slug}", "{id}-{slug}", "{slug}", "team/{type}/{id}", "{type}_{id}"] {
            try BranchNameTemplate.validate(template)
        }
    }

    @Test func unknownPlaceholdersAndStrayBracesAreRejected() {
        #expect(throws: BranchNameTemplateError.unknownPlaceholder("user")) { try BranchNameTemplate.validate("{user}/{id}") }
        #expect(throws: BranchNameTemplateError.unbalancedBrace) { try BranchNameTemplate.validate("{id") }
        #expect(throws: BranchNameTemplateError.unbalancedBrace) { try BranchNameTemplate.validate("id}") }
        #expect(throws: BranchNameTemplateError.unbalancedBrace) { try BranchNameTemplate.validate("{{id}}") }
    }

    @Test func templatesWithoutIdOrSlugAreRejected() {
        #expect(throws: BranchNameTemplateError.missingIdentifierOrSlug) { try BranchNameTemplate.validate("{type}/work") }
        #expect(throws: BranchNameTemplateError.missingIdentifierOrSlug) { try BranchNameTemplate.validate("") }
    }

    @Test func gitInvalidRefCharactersAreRejected() {
        for template in [
            "{id} {slug}", "{id}..{slug}", "-{id}", "/{id}", "{id}/", "{id}.lock", "{id}:{slug}", "{id}~{slug}", "{id}\t", "{id}^", "{id}?", "a@{b}",
        ] {
            #expect(throws: BranchNameTemplateError.self, "\(template)") { try BranchNameTemplate.validate(template) }
        }
    }

    @Test func anInvalidTemplateFallsBackToTheDefaultName() {
        let task = item(title: "Add the menu")
        #expect(BranchNameBuilder.branchName(for: task, template: "{nope}") == "feature/abc-12-add-the-menu")
        #expect(BranchNameBuilder.branchName(for: task, template: "a..{id}") == "feature/abc-12-add-the-menu")
    }

    @Test func everyRenderedNameIsAValidRef() {
        let titles = ["--force", "../../etc", "a..b", "x.lock", "@{u}", "name~^:?*[\\", ".hidden", "trailing."]
        for template in ["{type}/{id}-{slug}", "{slug}", "{id}/{slug}", "{slug}.{id}"] {
            for title in titles {
                #expect(
                    GitRefValidator.isValidBranchName(BranchNameBuilder.branchName(for: item(identifier: "-1", title: title), template: template)))
            }
        }
    }

    @Test func theExampleShowsTheTemplate() {
        #expect(BranchNameTemplate.example(for: BranchNameTemplate.defaultValue) == "feature/abc-123-add-export")
        #expect(BranchNameTemplate.example(for: "{id}") == "abc-123")
        #expect(BranchNameTemplate.example(for: "{bad}") == nil)
    }
}
