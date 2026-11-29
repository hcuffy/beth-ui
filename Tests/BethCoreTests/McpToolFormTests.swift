import Foundation
import Testing

@testable import BethCore

struct McpToolFormTests {
    private func fields() throws -> [McpFormField] {
        McpToolForm.fields(from: try McpSchemaFixtures.value(McpSchemaFixtures.mixed))
    }

    @Test func requiredFieldsComeFirstThenTheRestSortedByName() throws {
        let names = try fields().map(\.name)
        #expect(names == ["query", "limit", "alpha", "either", "filter", "ids", "mixedEnum", "nullable", "ratio", "tags", "untyped", "zeta"])
    }

    @Test func kindsFollowTheSchema() throws {
        let byName = Dictionary(uniqueKeysWithValues: try fields().map { ($0.name, $0) })
        #expect(byName["query"]?.kind == .text)
        #expect(byName["limit"]?.kind == .integer)
        #expect(byName["alpha"]?.kind == .choice(["one", "two"]))
        #expect(byName["ratio"]?.kind == .number)
        #expect(byName["zeta"]?.kind == .boolean)
        #expect(byName["tags"]?.kind == .textList)
        #expect(byName["ids"]?.kind == .json)
        #expect(byName["filter"]?.kind == .json)
        #expect(byName["either"]?.kind == .json)
        #expect(byName["untyped"]?.kind == .json)
        #expect(byName["mixedEnum"]?.kind == .json || byName["mixedEnum"]?.kind == .text)
        #expect(byName["nullable"]?.kind == .text)
    }

    @Test func titlesDescriptionsRequirednessAndDefaults() throws {
        let byName = Dictionary(uniqueKeysWithValues: try fields().map { ($0.name, $0) })
        #expect(byName["query"]?.title == "Search query")
        #expect(byName["query"]?.description == "What to find")
        #expect(byName["query"]?.isRequired == true)
        #expect(byName["alpha"]?.title == "alpha")
        #expect(byName["alpha"]?.isRequired == false)
        #expect(byName["limit"]?.defaultText == "10")
        #expect(byName["alpha"]?.defaultText == "two")
        #expect(byName["zeta"]?.defaultText == "true")
        #expect(byName["tags"]?.defaultText == "a\nb")
        #expect(byName["query"]?.defaultText == nil)
    }

    @Test func requiredNamesWithoutPropertiesAreIgnored() throws {
        #expect(try fields().contains { $0.name == "missing" } == false)
    }

    @Test func schemasWithoutPropertiesGiveNoFields() throws {
        #expect(McpToolForm.fields(from: try McpSchemaFixtures.value(McpSchemaFixtures.noProperties)).isEmpty)
        #expect(McpToolForm.fields(from: .null).isEmpty)
    }
}
