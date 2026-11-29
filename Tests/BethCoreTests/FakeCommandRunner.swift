import BethCore
import Foundation
import Synchronization

struct FakeCommandRunner: CommandRunner {
    let handler: @Sendable (CommandRequest) throws -> CommandResult

    func run(_ request: CommandRequest) async throws -> CommandResult {
        try handler(request)
    }
}

enum GitFixtures {
    static let cleanStatus = """
        # branch.oid 1234567890abcdef1234567890abcdef12345678
        # branch.head main
        # branch.upstream origin/main
        # branch.ab +0 -0
        """

    static let dirtyStatus = """
        # branch.oid 1234567890abcdef1234567890abcdef12345678
        # branch.head feature/login
        # branch.upstream origin/feature/login
        # branch.ab +2 -3
        1 .M N... 100644 100644 100644 aaaa bbbb Sources/App.swift
        1 A. N... 000000 100644 100644 0000 cccc Sources/New.swift
        2 R. N... 100644 100644 100644 dddd eeee R100 Sources/Renamed.swift\tSources/Old.swift
        u UU N... 100644 100644 100644 100644 ffff gggg hhhh Sources/Conflict.swift
        ? notes.txt
        ! ignored.log
        """

    static let detachedStatus = """
        # branch.oid abcdef1234567890abcdef1234567890abcdef12
        # branch.head (detached)
        """

    static let noUpstreamStatus = """
        # branch.oid 1234567890abcdef1234567890abcdef12345678
        # branch.head topic
        """

    static let branches = """
        main\t1700000000\t*
        feature/login\t1700500000\t
        old-experiment\t1600000000\t
        """

    static let worktrees = """
        worktree /work/alpha-service
        HEAD 1234567890abcdef1234567890abcdef12345678
        branch refs/heads/main

        worktree /work/alpha-service-hotfix
        HEAD abcdef1234567890abcdef1234567890abcdef12
        detached

        worktree /work/alpha-service-feature
        HEAD 1111111111111111111111111111111111111111
        branch refs/heads/feature/login
        """

    static func healthyRunner() -> FakeCommandRunner {
        FakeCommandRunner { request in
            switch GitInvocation.subcommand(of: request) {
            case "config": CommandResult(standardOutput: "", exitCode: 1)
            case "status": CommandResult(standardOutput: cleanStatus)
            case "for-each-ref": CommandResult(standardOutput: branches)
            default: CommandResult(standardOutput: worktrees)
            }
        }
    }
}

final class RequestLog: Sendable {
    private let storage = Mutex<[CommandRequest]>([])

    var requests: [CommandRequest] { storage.withLock { $0 } }

    var subcommands: [String] { requests.compactMap { GitInvocation.subcommand(of: $0) } }

    func record(_ request: CommandRequest) {
        storage.withLock { $0.append(request) }
    }
}
