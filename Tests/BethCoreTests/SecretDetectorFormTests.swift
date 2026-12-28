import Foundation
import Testing

@testable import BethCore

struct SecretDetectorFormTests {
    private static let token = "ghp_" + String(repeating: "a1B2", count: 9)

    @Test func aTokenUsedAsUrlUserNameIsSecret() {
        #expect(SecretDetector.isSecretLikeValue("https://\(Self.token)@example.com/x"))
        #expect(!SecretDetector.isSecretLikeValue("https://deploy@example.com/x"))
        #expect(!SecretDetector.isSecretLikeValue("ssh://git@example.com/x"))
    }

    @Test(arguments: [
        ["-u", "admin:hunter22"], ["--user", "admin:hunter22"], ["--user=admin:hunter22"], ["--proxy-user", "admin:hunter22"],
        ["-uadmin:hunter22"], ["-u", ":abc123"], ["-su", "admin:hunter22"], ["-U", "admin:hunter22"], ["--oauth2-bearer", "abc123"],
        ["--oauth2-bearer=abc123"],
    ])
    func credentialFlagsAreSecret(arguments: [String]) {
        #expect(SecretDetector.secretArgumentIndices(arguments).contains(arguments.count - 1))
    }

    @Test(arguments: [["-u", "admin"], ["--user", "1000:1000"], ["-u", "origin"], ["-u", "+%H:%M"], ["--user", "name:$PASSWORD_VAR"]])
    func plainUserArgumentsAreNotSecret(arguments: [String]) {
        #expect(SecretDetector.secretArgumentIndices(arguments).isEmpty)
    }

    @Test(arguments: [
        "DB_PASSWORD=hunter22", "password: correcthorsebattery", "export DB_PASSWORD='hunter22'", "password: hunter22", "DB_PASSWORD=correcthorse",
        "\"apiKey\": \"abc12345\"", "curl -u admin:" + "hunter22 https://example.com",
    ])
    func assignmentsWithSecretNamesAreSecret(text: String) {
        #expect(SecretDetector.containsSecretLikeValue(text))
    }

    @Test(arguments: [
        "DB_HOST=database1", "password = currentpassword", "pwd=workspace", "secret: kubernetes", "password = confirmationpassword", "password: \"\"",
        "password: <redacted>", "password: required", "password = passwordField", "let token: TokenType",
        "sessionKey = makeKey(for: 1)", "PASSWORD=${DB_PASSWORD}", "password: <your-password>",
        "if password == expected1", "case Token::variant12", "author: Someone", "docker run -u 1000:1000 image",
    ])
    func ordinaryTextIsNotSecret(text: String) {
        #expect(!SecretDetector.containsSecretLikeValue(text))
    }

    @Test(.timeLimit(.minutes(1))) func longHostileLinesFinish() {
        for piece in ["a", "a:", "a=", "password:", "-u ", "a@"] {
            _ = SecretDetector.containsSecretLikeValue(String(repeating: piece, count: 50_000 / piece.count))
        }
    }
}
