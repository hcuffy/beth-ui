import Testing

@testable import BethCore

@Suite struct SecretDetectorTests {
    @Test(arguments: [
        "TMETRIC_API_TOKEN", "OPENAI_API_KEY", "GITLAB_PAT", "SESSION_COOKIE", "DB_PASSWORD", "Authorization", "AWS_CREDENTIALS", "SENTRY_DSN",
    ])
    func secretNames(name: String) {
        #expect(SecretDetector.isSecretLikeName(name))
    }

    @Test(arguments: ["PATH", "HOME", "NODE_ENV", "LOG_LEVEL", "PORT", "COMPATIBILITY_MODE"])
    func plainNames(name: String) {
        #expect(!SecretDetector.isSecretLikeName(name))
    }

    @Test(arguments: [
        "glpat-AbCdEf1234567890xyz", "ghp" + "_AbCdEf1234567890abcdefABCDEF123456", "xoxp" + "-1234-5678-abcdef", "Bearer abcdef1234567890abcd",
        "postgres://user:hunter2pass@db.example.com/app", "https://api.example.com/v1?api_key=abcdefgh1234",
        "eyJhbGciOi.eyJzdWIiOi.SflKxwRJSMeKKF2QT4fwpMeJf36P", "Zx8qW2mN7vB4kL9pR3tY6uH1jD5sA0cE",
    ])
    func secretValues(value: String) {
        #expect(SecretDetector.isSecretLikeValue(value))
    }

    @Test(arguments: [
        "/path/to/server/dist/index.js", "https://example.com/mcp", "production", "@modelcontextprotocol/server-filesystem", "--verbose",
        "aaaaaaaaaaaaaaaaaaaaaaaaaaaa", "example-token",
    ])
    func plainValues(value: String) {
        #expect(!SecretDetector.isSecretLikeValue(value))
    }

    @Test func textScanFindsAssignedTokens() {
        #expect(SecretDetector.containsSecretLikeValue("let client = Client(token: \"glpat-AbCdEf1234567890xyz\")"))
        #expect(SecretDetector.containsSecretLikeValue("API_KEY=Zx8qW2mN7vB4kL9pR3tY6uH1jD5sA0cE"))
        #expect(SecretDetector.containsSecretLikeValue("headers: Authorization: Bearer abcdef1234567890abcd"))
        #expect(SecretDetector.containsSecretLikeValue("-----BEGIN OPENSSH " + "PRIVATE KEY-----\nabc\n"))
        #expect(!SecretDetector.containsSecretLikeValue("func greet(name: String) -> String {\n    return \"Hello \" + name\n}"))
    }

    @Test(arguments: [
        ".env", ".env.local", "config/prod.env", "certs/server.pem", "id_ed25519", "app/client_secret.json", ".npmrc", "infra/main.tfvars",
    ])
    func secretPaths(path: String) {
        #expect(SecretDetector.isSecretLikePath(path))
    }

    @Test(arguments: ["Sources/App.swift", "README.md", "package.json", ".envrc.example.md"])
    func plainPaths(path: String) {
        #expect(!SecretDetector.isSecretLikePath(path))
    }

    @Test func secretArguments() {
        let arguments = ["server.js", "--api-key", "plainlookingvalue", "--token=abc", "--verbose", "glpat-AbCdEf1234567890xyz", "--port", "8080"]
        #expect(SecretDetector.secretArgumentIndices(arguments) == [2, 3, 5])
    }
}
