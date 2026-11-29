import Testing

@testable import BethCore

struct CustomAccountValidatorTests {
    @Test(arguments: [
        "https://api.example.com", "https://api.example.com/v1/", "http://localhost:8080", "http://127.0.0.1/mcp", "http://[::1]:3000/mcp",
        "HTTP://LOCALHOST",
    ])
    func acceptsAllowedUrls(text: String) {
        #expect(CustomAccountValidator.urlMessage(text) == nil)
    }

    @Test(arguments: [
        "", "api.example.com", "http://api.example.com", "ftp://example.com", "https://", "file:///etc/passwd", "http://localhost.example.com",
        "https://user:secret@example.com", "javascript:alert(1)", "http://192.168.0.1",
    ])
    func rejectsOtherUrls(text: String) {
        #expect(CustomAccountValidator.urlMessage(text) != nil)
    }

    @Test(arguments: ["X-Api-Key", "Authorization", "x_token", "A.b-c~1", "X!#$%&'*+^`|"])
    func acceptsHeaderTokens(name: String) {
        #expect(CustomAccountValidator.headerNameMessage(name) == nil)
    }

    @Test(arguments: ["", "X Api", "X:Key", "Schlüssel", "a/b", "a\nb", "a(b)", "a,b", "a;b", "a\"b"])
    func rejectsInvalidHeaderTokens(name: String) {
        #expect(CustomAccountValidator.headerNameMessage(name) != nil)
    }

    @Test(arguments: ["API_KEY", "_x", "a1"])
    func acceptsEnvironmentNames(name: String) {
        #expect(CustomAccountValidator.environmentNameMessage(name) == nil)
    }

    @Test(arguments: ["", "1A", "A-B", "A B", "A=B"])
    func rejectsEnvironmentNames(name: String) {
        #expect(CustomAccountValidator.environmentNameMessage(name) != nil)
    }

    @Test func commandRules() {
        #expect(CustomAccountValidator.commandMessage("/usr/local/bin/server") == nil)
        #expect(CustomAccountValidator.commandMessage("npx") == nil)
        #expect(CustomAccountValidator.commandMessage("") != nil)
        #expect(CustomAccountValidator.commandMessage("./server") != nil)
        #expect(CustomAccountValidator.commandMessage("npx -y server") != nil)
        #expect(CustomAccountValidator.commandMessage("npx\nrm") != nil)
    }

    @Test func nameRules() {
        #expect(CustomAccountValidator.nameMessage("Example") == nil)
        #expect(CustomAccountValidator.nameMessage("   ") != nil)
        #expect(CustomAccountValidator.nameMessage(String(repeating: "a", count: 81)) != nil)
    }
}
