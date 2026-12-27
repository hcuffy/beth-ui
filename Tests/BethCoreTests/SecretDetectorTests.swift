import Foundation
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

    @Test(arguments: TestSecrets.slashCredentials)
    func secretValuesWithSlashes(value: String) {
        #expect(SecretDetector.isSecretLikeValue(value))
        #expect(SecretDetector.containsSecretLikeValue("aws_secret_access_key = \(value)"))
        #expect(SecretDetector.containsSecretLikeValue("AWS_SECRET=\"\(value)\""))
    }

    @Test(arguments: [
        "/Users/example/Library/Developer9/BethProject", "/usr/local/Cellar/OpenSSL3/include/openssl",
        "Sources/BethCore/Security/SecretDetector2", "src/components/UserProfile2/AvatarImage", "../Fixtures/Version2/SampleResponse/Data",
        "./build/Release/Beth4Tests/output", "~/Projects/Example9/DerivedData/Logs", "Tests/BethCoreTests/Fixtures/issue42.json",
        "https://example.com/Ab3dE6gH9jK2mN5pQ8sT1vW4yZ7", "github.com/example/Repo2/pull/1234/Files", "feature/ABC1234addNewLoginScreen/part2",
        "DIR=/opt/Example9/Caches/ModuleCache", "/Zx8qW2mN7vB4kL9pR3tY6uH1jD5sA0cE",
    ])
    func pathsAndUrlsAreNotSecrets(value: String) {
        #expect(!SecretDetector.isSecretLikeValue(value))
        #expect(!SecretDetector.containsSecretLikeValue("see \(value) for details"))
    }

    @Test func slashValuesNeedThirtyTwoCharacters() {
        #expect(TestSecrets.shortestSlashCredential.count == 32)
        #expect(SecretDetector.isSecretLikeValue(TestSecrets.shortestSlashCredential))
        #expect(!SecretDetector.isSecretLikeValue(TestSecrets.tooShortSlashValue))
    }

    @Test(arguments: TestSecrets.slashValuesMissingACharacterClass)
    func slashValuesNeedDigitsAndBothCases(value: String) {
        #expect(!SecretDetector.isSecretLikeValue(value))
    }

    @Test func longLowercaseRunsAreCheckedQuickly() {
        let elapsed = ContinuousClock().measure { _ = SecretDetector.isSecretLikeValue(TestSecrets.backtrackingBait) }
        #expect(elapsed < .seconds(1))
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

    @Test(arguments: [
        ["--header", "Authorization: Bearer abc123"], ["-H", "X-Api-Key: plainvalue"], ["--header", "Cookie: id=1"],
        ["--Header", "X-Api-Key: plainvalue"], ["--headers", "X-Api-Key: plainvalue"],
    ])
    func secretHeaderValueArguments(arguments: [String]) {
        #expect(SecretDetector.secretArgumentIndices(arguments) == [1])
    }

    @Test(arguments: [
        "--header=Authorization: Bearer abc123", "-H=X-Api-Key: plainvalue", "-HX-Api-Key: plainvalue", "-HAuthorization: Bearer abc123",
        "--HEADERS=X-Api-Key: plainvalue",
    ])
    func secretHeaderAssignmentArguments(argument: String) {
        #expect(SecretDetector.secretArgumentIndices([argument]) == [0])
    }

    @Test func tokensInsideArgumentsAreFound() {
        let arguments = ["Authorization: Bearer abcdef1234567890abcd", "say glpat-AbCdEf1234567890xyz now"]
        #expect(SecretDetector.secretArgumentIndices(arguments) == [0, 1])
    }

    @Test(arguments: [
        ["-H", "Accept: application/json"], ["--header=Accept: application/json"], ["-h", "Authorization: help"], ["-HAccept: application/json"],
    ])
    func plainHeaderArguments(arguments: [String]) {
        #expect(SecretDetector.secretArgumentIndices(arguments).isEmpty)
    }

    @Test func aSecretHeaderArgumentIsNeverStoredPlain() {
        let arguments: [CustomArgument] = [.plain("mcp-remote"), .plain("--header"), .plain("X-Api-Key: plainvalue")]
        let transport = McpTransportConfig.stdio(command: "npx", arguments: arguments, environment: [])
        let account = CustomAccount(id: UUID(), name: "Remote", kind: .mcp(CustomMcpConfig(isEnabled: true, transport: transport)))
        #expect(CustomSecretPolicy.plainViolation(in: account) == "argument 3")
        let migrated = CustomSecretMigration.migrate([account])
        #expect(migrated.secrets.values.sorted() == ["X-Api-Key: plainvalue"])
    }
}
