import Foundation
import Testing

@testable import BethCore

struct McpToolRiskTests {
    private func descriptor(_ name: String, readOnly: Bool? = nil, destructive: Bool? = nil) -> McpToolDescriptor {
        McpToolDescriptor(name: name, annotations: McpToolAnnotations(readOnlyHint: readOnly, destructiveHint: destructive))
    }

    @Test func classificationTable() {
        let table: [(McpToolDescriptor, McpToolRisk)] = [
            (descriptor("get_issue", readOnly: true), .readOnly),
            (descriptor("get_issue"), .write),
            (descriptor("list_items", readOnly: true, destructive: false), .readOnly),
            (descriptor("create_issue", readOnly: true), .write),
            (descriptor("save_comment", readOnly: true), .write),
            (descriptor("send_message", readOnly: true), .write),
            (descriptor("delete_issue", readOnly: true), .destructive),
            (descriptor("delete_issue"), .destructive),
            (descriptor("issue_delete", readOnly: true), .destructive),
            (descriptor("deleteIssue"), .destructive),
            (descriptor("issueDelete", readOnly: true), .destructive),
            (descriptor("github__remove_label"), .destructive),
            (descriptor("github__get_label", readOnly: true), .readOnly),
            (descriptor("mcp__server__create_thing", readOnly: true), .write),
            (descriptor("update_thing", destructive: true), .destructive),
            (descriptor("force_push"), .destructive),
            (descriptor("Reset_Cache", readOnly: true), .destructive),
            (descriptor("search", readOnly: true), .readOnly),
            (descriptor("search"), .write),
        ]
        for (tool, expected) in table {
            #expect(McpToolRisk.classify(tool) == expected, "\(tool.name)")
        }
    }

    @Test func newWriteVerbsAreNotTrustedDespiteReadOnlyHint() {
        let verbs = [
            "run", "execute", "exec", "edit", "insert", "upload", "publish", "deploy", "reply", "comment", "approve", "invite", "assign", "close",
            "rename", "upsert", "modify", "trigger",
        ]
        for verb in verbs {
            let suffixed = "\(verb)_thing"
            let camel = verb + "Thing"
            let hyphen = "\(verb)-thing"
            for name in [verb, suffixed, camel, hyphen, "server__\(suffixed)"] {
                #expect(McpToolRisk.classify(descriptor(name, readOnly: true)) == .write, "\(name)")
                #expect(McpToolRisk.classify(descriptor(name)) == .write, "\(name)")
            }
        }
        #expect(McpToolRisk.classify(descriptor("runtime_info", readOnly: true)) == .readOnly)
        #expect(McpToolRisk.classify(descriptor("get_comment", readOnly: true)) == .readOnly)
    }

    @Test func newDestructiveWordsAreDestructive() {
        let words = ["uninstall", "clear", "terminate", "disable", "overwrite", "replace"]
        for word in words {
            for name in [word, "\(word)_thing", "thing_\(word)", word + "Thing", "thing" + word.capitalized] {
                #expect(McpToolRisk.classify(descriptor(name, readOnly: true)) == .destructive, "\(name)")
            }
        }
    }

    @Test func onlyReadOnlyNeedsNoConfirmation() {
        #expect(!McpToolRisk.readOnly.needsConfirmation)
        #expect(McpToolRisk.write.needsConfirmation)
        #expect(McpToolRisk.destructive.needsConfirmation)
    }
}
