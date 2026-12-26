import BethCore
import Foundation
import Testing

struct GitChangeMatcherTests {
    @Test func directoryLevelEventsMapToDirectRepositories() {
        let matcher = GitChangeMatcher(folderPath: "/work")
        let paths = [
            "/work/alpha-service/.git/",
            "/work/beta-app/.git/refs/heads",
            "/work/gamma/.git/HEAD",
            "/work/delta/.git/index.lock",
            "/work/epsilon/.git/objects/ab",
            "/work/zeta/.git/logs",
            "/work/alpha-service/Sources",
            "/work/alpha-service/.gitignore",
            "/work/alpha-service/nested/inner/.git/",
        ]
        #expect(matcher.affectedRepositoryPaths(in: paths) == ["/work/alpha-service", "/work/beta-app", "/work/gamma"])
    }

    @Test func gitFileRepositoriesMatchThroughTheirResolvedGitDirectory() {
        let matcher = GitChangeMatcher(folderPath: "/work")
        matcher.update(gitDirectories: ["/elsewhere/main/.git/worktrees/linked": "/work/linked"])
        #expect(matcher.externalDirectories == ["/elsewhere/main/.git/worktrees/linked"])
        #expect(matcher.affectedRepositoryPaths(in: ["/elsewhere/main/.git/worktrees/linked/"]) == ["/work/linked"])
        #expect(matcher.affectedRepositoryPaths(in: ["/elsewhere/main/.git/worktrees/other/"]).isEmpty)
    }

    @Test func gitDirectoriesInsideTheFolderAreNotExternal() {
        let matcher = GitChangeMatcher(folderPath: "/work")
        matcher.update(gitDirectories: ["/work/alpha/.git": "/work/alpha"])
        #expect(matcher.externalDirectories.isEmpty)
    }

    @Test func gitConfigChangesTriggerARescan() {
        let matcher = GitChangeMatcher(folderPath: "/work")
        let paths = ["/work/alpha/.git/config", "/work/beta/.git/config.worktree", "/work/gamma/.git/config.lock"]
        #expect(matcher.affectedRepositoryPaths(in: paths) == ["/work/alpha", "/work/beta"])
        matcher.update(gitDirectories: ["/elsewhere/main/.git/worktrees/linked": "/work/linked"])
        #expect(matcher.affectedRepositoryPaths(in: ["/elsewhere/main/.git/worktrees/linked/config.worktree"]) == ["/work/linked"])
    }
}
