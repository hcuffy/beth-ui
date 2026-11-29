import Testing

@testable import BethCore

struct McpWidgetEligibilityTests {
    private let readOnly = McpToolDescriptor(name: "get_issue", annotations: McpToolAnnotations(readOnlyHint: true))

    @Test func readOnlyToolWithPlainArgumentsIsAllowed() {
        #expect(McpWidgetEligibility.evaluate(tool: readOnly, arguments: ["id": .string("ABC-1")]) == .allowed)
    }

    @Test func writeAndDestructiveToolsAreRefused() {
        let write = McpToolDescriptor(name: "create_issue")
        let destructive = McpToolDescriptor(name: "delete_issue", annotations: McpToolAnnotations(readOnlyHint: true))
        #expect(McpWidgetEligibility.evaluate(tool: write, arguments: [:]) == .notReadOnly)
        #expect(McpWidgetEligibility.evaluate(tool: destructive, arguments: [:]) == .notReadOnly)
    }

    @Test func secretLikeNamesAndValuesAreRefused() {
        #expect(McpWidgetEligibility.evaluate(tool: readOnly, arguments: ["api_token": .string("x")]) == .secretLike(field: "api_token"))
        let value = JsonValue.string(TestSecrets.githubToken)
        #expect(McpWidgetEligibility.evaluate(tool: readOnly, arguments: ["query": value]) == .secretLike(field: "query"))
        let nested = JsonValue.object(["filter": .object(["password": .number(1)])])
        #expect(McpWidgetEligibility.evaluate(tool: readOnly, arguments: ["options": nested]) == .secretLike(field: "password"))
    }
}
