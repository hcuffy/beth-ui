import Foundation

@testable import BethCore

enum McpSchemaFixtures {
    static let mixed = """
        {
          "type": "object",
          "required": ["query", "limit", "missing"],
          "properties": {
            "zeta": {"type": "boolean", "description": "A flag", "default": true},
            "query": {"type": "string", "title": "Search query", "description": "What to find"},
            "limit": {"type": "integer", "default": 10},
            "alpha": {"type": "string", "enum": ["one", "two"], "default": "two"},
            "ratio": {"type": "number"},
            "tags": {"type": "array", "items": {"type": "string"}, "default": ["a", "b"]},
            "ids": {"type": "array", "items": {"type": "integer"}},
            "filter": {"type": "object"},
            "either": {"anyOf": [{"type": "string"}, {"type": "number"}]},
            "nullable": {"type": ["string", "null"]},
            "untyped": {},
            "mixedEnum": {"type": "string", "enum": ["a", 1]}
          }
        }
        """

    static let noProperties = #"{"type": "object"}"#

    static func value(_ text: String) throws -> JsonValue {
        try JSONDecoder().decode(JsonValue.self, from: Data(text.utf8))
    }
}
