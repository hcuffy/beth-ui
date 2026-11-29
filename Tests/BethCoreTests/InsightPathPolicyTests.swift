import Testing

@testable import BethCore

struct InsightPathPolicyTests {
    @Test(arguments: [
        ".env", ".env.local", ".ENV.production", "server.pem", "tls.key", "store.p12", "id_rsa", "id_ed25519.pub", "release.keystore", ".netrc",
        ".npmrc", ".pypirc", "credentials", "credentials.json", "api-token.txt", "my_Secrets.yml", "service-account-prod.json", "kubeconfig",
        ".leakcheck", ".ssh", ".aws", ".gnupg", ".kube", ".git",
    ])
    func protectsEveryListedName(name: String) {
        #expect(InsightPathPolicy.isProtectedName(name))
        #expect(InsightPathPolicy.isProtected(path: "/Users/example/project/\(name)"))
    }

    @Test func protectsNestedFilesAndFolders() {
        #expect(InsightPathPolicy.isProtected(path: "/Users/example/app/config/.env.local"))
        #expect(InsightPathPolicy.isProtected(path: "/Users/example/app/secrets/readme.md"))
        #expect(InsightPathPolicy.isProtected(path: "/Users/example/app/.git/HEAD"))
        #expect(InsightPathPolicy.isProtected(path: "/Users/example/.ssh/config"))
        #expect(InsightPathPolicy.isProtected(path: "/Users/example/.config/gh/hosts.yml"))
    }

    @Test func configAloneIsNotProtected() {
        #expect(!InsightPathPolicy.isProtected(path: "/Users/example/.config/other/settings.json"))
        #expect(!InsightPathPolicy.isProtected(path: "/Users/example/.config"))
    }

    @Test func ordinaryPathsAreAllowed() {
        #expect(!InsightPathPolicy.isProtected(path: "/Users/example/project/Sources/main.swift"))
        #expect(!InsightPathPolicy.isProtected(path: "/Users/example/.claude/skills/deploy/SKILL.md"))
        #expect(!InsightPathPolicy.isProtected(path: "/Users/example/project/Package.swift"))
    }
}
