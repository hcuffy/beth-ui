import Foundation
import Testing

@testable import BethCore

struct JsonValueTests {
    @Test func roundTripsAllKinds() throws {
        let text = #"{"a":null,"b":true,"c":1.5,"d":"x","e":[1,"y",{"f":false}],"g":{}}"#
        let value = try McpSchemaFixtures.value(text)
        let encoded = try JSONEncoder().encode(value)
        #expect(try JSONDecoder().decode(JsonValue.self, from: encoded) == value)
        #expect(value["b"] == .bool(true))
        #expect(value["c"] == .number(1.5))
        #expect(value["e"]?.arrayValue?.count == 3)
    }

    @Test func numbersAreNotConfusedWithBooleans() throws {
        #expect(try McpSchemaFixtures.value("1") == .integer(1))
        #expect(try McpSchemaFixtures.value("true") == .bool(true))
    }

    @Test func rendersSortedKeysAndIntegersWithoutFraction() throws {
        let value = try McpSchemaFixtures.value(#"{"b":2,"a":[1,2.5,"q\"/"],"c":{},"d":[],"e":null}"#)
        let expected = """
            {
              "a": [
                1,
                2.5,
                "q\\"/"
              ],
              "b": 2,
              "c": {},
              "d": [],
              "e": null
            }
            """
        #expect(value.renderedText == expected)
    }

    @Test func rendersScalars() {
        #expect(JsonValue.number(3).renderedText == "3")
        #expect(JsonValue.number(-0.25).renderedText == "-0.25")
        #expect(JsonValue.string("hi").renderedText == "\"hi\"")
        #expect(JsonValue.bool(false).renderedText == "false")
    }

    @Test func toolCallParamsEncodeStructuredArguments() throws {
        let params = McpToolCallParams(name: "run", arguments: ["count": .number(2), "tags": .array([.string("a")]), "on": .bool(true)])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let text = String(decoding: try encoder.encode(params), as: UTF8.self)
        #expect(text == #"{"arguments":{"count":2,"on":true,"tags":["a"]},"name":"run"}"#)
    }

    @Test func stringArgumentsConvenienceKeepsTMetricShape() {
        let call = McpToolCall(name: "x", arguments: ["note": "hello"])
        #expect(call.arguments == ["note": .string("hello")])
    }
}
