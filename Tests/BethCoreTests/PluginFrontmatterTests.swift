import Testing

@testable import BethCore

struct PluginFrontmatterTests {
    @Test func parsesLeadingBlockWithQuotes() {
        let text = "---\ndescription: \"Plan a sprint\"\nargument-hint: '[team]'\nother: value\n---\nbody: ignored\n"
        let fields = PluginFrontmatter.parse(text)
        #expect(fields["description"] == "Plan a sprint")
        #expect(fields["argument-hint"] == "[team]")
        #expect(fields["body"] == nil)
    }

    @Test func ignoresTextWithoutLeadingBlock() {
        #expect(PluginFrontmatter.parse("intro\n---\ndescription: x\n---\n").isEmpty)
        #expect(PluginFrontmatter.parse("---\ndescription: never closed\n").isEmpty)
    }

    @Test func sanitizesAndCapsValues() {
        let long = String(repeating: "a", count: 500)
        let fields = PluginFrontmatter.parse("---\ndescription: \(long)\nname: bad\u{1B}[31mname\n---\n")
        #expect(fields["description"]?.count == PluginFrontmatter.valueLimit)
        #expect(fields["name"]?.contains("\u{1B}") == false)
    }

    @Test func joinsFoldedBlockValues() {
        let fields = PluginFrontmatter.parse("---\ndescription: >\n  first line\n  second line\nname: demo\n---\n")
        #expect(fields["description"] == "first line second line")
        #expect(fields["name"] == "demo")
    }

    @Test func namesFollowTheAllowedPattern() {
        #expect(PluginNaming.isValidName("sprint-planning.v2"))
        #expect(!PluginNaming.isValidName("-bad"))
        #expect(!PluginNaming.isValidName("has space"))
        #expect(!PluginNaming.isValidName("a:b"))
        #expect(!PluginNaming.isValidName(String(repeating: "a", count: 101)))
        #expect(PluginNaming.isValidPluginId("demo@market"))
        #expect(PluginNaming.isValidPluginId("demo"))
        #expect(!PluginNaming.isValidPluginId("demo@"))
        #expect(!PluginNaming.isValidPluginId("-rf; ls"))
    }
}
