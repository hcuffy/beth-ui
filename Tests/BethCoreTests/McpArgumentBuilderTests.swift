import Foundation
import Testing

@testable import BethCore

struct McpArgumentBuilderTests {
    private let fields = [
        McpFormField(name: "query", kind: .text, isRequired: true),
        McpFormField(name: "count", kind: .integer),
        McpFormField(name: "ratio", kind: .number),
        McpFormField(name: "flag", kind: .boolean),
        McpFormField(name: "tags", kind: .textList),
        McpFormField(name: "extra", kind: .json),
        McpFormField(name: "mode", kind: .choice(["a", "b"])),
    ]

    @Test func buildsTypedArgumentsAndOmitsEmptyOptionals() throws {
        let values = [
            "query": "find me", "count": "3", "ratio": "0.5", "flag": "true", "tags": "a\n\n b \n", "extra": #"{"k":[1,2]}"#, "mode": "b",
        ]
        let result = try McpArgumentBuilder.arguments(fields, values: values)
        #expect(result["query"] == .string("find me"))
        #expect(result["count"] == .integer(3))
        #expect(result["ratio"] == .number(0.5))
        #expect(result["flag"] == .bool(true))
        #expect(result["tags"] == .array([.string("a"), .string(" b ")]))
        #expect(result["extra"] == .object(["k": .array([.integer(1), .integer(2)])]))
        let minimal = try McpArgumentBuilder.arguments(fields, values: ["query": "x", "count": "  ", "mode": ""])
        #expect(minimal == ["query": .string("x")])
    }

    @Test func emptyRequiredFieldNamesTheField() {
        #expect(throws: McpArgumentError.missing(field: "query")) { try McpArgumentBuilder.arguments(fields, values: ["query": " "]) }
        #expect(McpArgumentError.missing(field: "query").message == "query is required.")
    }

    @Test func invalidValuesAreRejected() {
        #expect(throws: McpArgumentError.invalidInteger(field: "count")) {
            try McpArgumentBuilder.arguments(fields, values: ["query": "x", "count": "1.5"])
        }
        #expect(throws: McpArgumentError.invalidNumber(field: "ratio")) {
            try McpArgumentBuilder.arguments(fields, values: ["query": "x", "ratio": "abc"])
        }
        #expect(throws: McpArgumentError.invalidBoolean(field: "flag")) {
            try McpArgumentBuilder.arguments(fields, values: ["query": "x", "flag": "yes"])
        }
        #expect(throws: McpArgumentError.invalidJson(field: "extra")) {
            try McpArgumentBuilder.arguments(fields, values: ["query": "x", "extra": "{nope"])
        }
    }

    @Test func wholeNumberWithFractionDigitsIsAnInteger() throws {
        let result = try McpArgumentBuilder.arguments(fields, values: ["query": "x", "count": "4.0"])
        #expect(result["count"] == .integer(4))
    }

    @Test func largeIntegersAreSentExactlyAsJsonIntegers() throws {
        let result = try McpArgumentBuilder.arguments(fields, values: ["query": "x", "count": "9007199254740993"])
        let encoded = try JSONEncoder().encode(JsonValue.object(result))
        #expect(String(decoding: encoded, as: UTF8.self).contains("\"count\":9007199254740993"))
    }

    @Test func secretLikeFieldsAreFoundByNameOrValue() {
        let secretFields = [
            McpFormField(name: "api_token", kind: .text), McpFormField(name: "note", kind: .text), McpFormField(name: "other", kind: .text),
            McpFormField(name: "empty_token", kind: .text),
        ]
        let values = ["api_token": "abc", "note": "ghp_abcdefghijklmnopqrstuvwxyz0123", "other": "plain words", "empty_token": ""]
        #expect(McpArgumentBuilder.secretLikeFields(secretFields, values: values) == ["api_token", "note"])
    }
}
