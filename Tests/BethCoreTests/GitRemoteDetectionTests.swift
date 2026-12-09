import Foundation
import Testing

@testable import BethCore

struct GitRemoteDetectionTests {
    private struct Repository {
        var remotes: [String] = []
        var upstreamRemote = ""
        var symbolicHead: String?
        var remoteBranches: Set<String> = []
    }

    private func queries(_ repository: Repository) -> GitRepositoryQueries {
        let runner = FakeCommandRunner { request in
            let arguments = Array(request.arguments.dropFirst(GitInvocation.safetyArguments.count))
            switch arguments.first {
            case "remote" where arguments.count == 1:
                return CommandResult(standardOutput: repository.remotes.map { $0 + "\n" }.joined())
            case "remote":
                return CommandResult(standardOutput: "https://example.com/team/\(arguments.last ?? "").git\n")
            case "for-each-ref":
                return CommandResult(standardOutput: "|\n*|\(repository.upstreamRemote)\n")
            case "symbolic-ref":
                guard let head = repository.symbolicHead else { return CommandResult(standardOutput: "", exitCode: 1) }
                return CommandResult(standardOutput: head + "\n")
            case "rev-parse":
                let found = repository.remoteBranches.contains(arguments.last ?? "")
                return CommandResult(standardOutput: found ? "abc123\n" : "", exitCode: found ? 0 : 1)
            default:
                return CommandResult(standardOutput: "", exitCode: 1)
            }
        }
        return GitRepositoryQueries(runner: runner, limiter: AsyncSemaphore(limit: 2))
    }

    @Test func noRemoteIsATypedError() async {
        await #expect(throws: GitRemoteError.noRemote) { try await queries(Repository()).resolveRemote(path: "/work/app") }
    }

    @Test func upstreamRemoteOfTheCurrentBranchWins() async throws {
        let repository = Repository(remotes: ["origin", "upstream"], upstreamRemote: "upstream")
        #expect(try await queries(repository).resolveRemote(path: "/work/app") == "upstream")
    }

    @Test func theOnlyRemoteIsUsedEvenWithoutAnUpstream() async throws {
        let repository = Repository(remotes: ["fork"])
        #expect(try await queries(repository).resolveRemote(path: "/work/app") == "fork")
    }

    @Test func originIsUsedWhenSeveralRemotesAndNoUpstream() async throws {
        let repository = Repository(remotes: ["upstream", "origin"])
        #expect(try await queries(repository).resolveRemote(path: "/work/app") == "origin")
    }

    @Test func anUpstreamThatIsNotARemoteIsIgnored() async throws {
        let repository = Repository(remotes: ["upstream", "origin"], upstreamRemote: ".")
        #expect(try await queries(repository).resolveRemote(path: "/work/app") == "origin")
    }

    @Test func severalRemotesWithoutOriginAskTheUser() async {
        let repository = Repository(remotes: ["zeta", "alpha"])
        await #expect(throws: GitRemoteError.ambiguousRemote(["zeta", "alpha"])) { try await queries(repository).resolveRemote(path: "/work/app") }
    }

    @Test func anOverrideIsUsedOnlyWhenTheRemoteExists() async throws {
        let repository = Repository(remotes: ["origin", "upstream"])
        let found = try await queries(repository).resolveRemote(path: "/work/app", override: GitRemoteOverride(remote: "upstream"))
        let missing = try await queries(repository).resolveRemote(path: "/work/app", override: GitRemoteOverride(remote: "gone"))
        #expect(found == "upstream")
        #expect(missing == "origin")
    }

    @Test func defaultBranchComesFromTheRemoteHead() async throws {
        let repository = Repository(symbolicHead: "upstream/develop", remoteBranches: ["main"])
        #expect(try await queries(repository).resolveDefaultBranch(path: "/work/app", remote: "upstream") == "develop")
    }

    @Test func defaultBranchFallsBackToMainThenMaster() async throws {
        let both = Repository(remoteBranches: ["refs/remotes/upstream/main", "refs/remotes/upstream/master"])
        #expect(try await queries(both).resolveDefaultBranch(path: "/work/app", remote: "upstream") == "main")
        let onlyMaster = Repository(remoteBranches: ["refs/remotes/upstream/master"])
        #expect(try await queries(onlyMaster).resolveDefaultBranch(path: "/work/app", remote: "upstream") == "master")
    }

    @Test func aHeadFromAnotherRemoteIsNotTrusted() async {
        let repository = Repository(symbolicHead: "origin/main")
        await #expect(throws: GitRemoteError.defaultBranchUnknown(remote: "upstream")) {
            try await queries(repository).resolveDefaultBranch(path: "/work/app", remote: "upstream")
        }
    }

    @Test func unknownDefaultBranchIsATypedError() async {
        await #expect(throws: GitRemoteError.defaultBranchUnknown(remote: "upstream")) {
            try await queries(Repository()).resolveDefaultBranch(path: "/work/app", remote: "upstream")
        }
    }

    @Test func aBranchOverrideIsUsedOnlyWhenItExists() async throws {
        let repository = Repository(symbolicHead: "origin/main", remoteBranches: ["refs/remotes/origin/release"])
        let found = try await queries(repository).resolveDefaultBranch(
            path: "/work/app", remote: "origin", override: GitRemoteOverride(defaultBranch: "release"))
        let missing = try await queries(repository).resolveDefaultBranch(
            path: "/work/app", remote: "origin", override: GitRemoteOverride(defaultBranch: "gone"))
        #expect(found == "release")
        #expect(missing == "main")
    }

    @Test func baseCombinesRemoteAndBranch() async throws {
        let repository = Repository(remotes: ["upstream"], symbolicHead: "upstream/trunk")
        let base = try await queries(repository).resolveBase(path: "/work/app")
        #expect(base == GitRemoteBase(remote: "upstream", branch: "trunk"))
    }

    @Test func remoteRepositoryParsesTheResolvedRemoteUrl() async {
        let repository = Repository(remotes: ["upstream"])
        let remote = await queries(repository).remoteRepository(path: "/work/app", override: nil)
        #expect(remote == RemoteRepository(host: "example.com", path: "team/upstream"))
    }

    @Test func unsafeRemoteNamesAreIgnored() async {
        let repository = Repository(remotes: ["--upload-pack=x", "a b"])
        await #expect(throws: GitRemoteError.noRemote) { try await queries(repository).resolveRemote(path: "/work/app") }
    }
}
