import BethCore
import Foundation
import Testing

struct NoMergeCallsTests {
    private static let forbidden: [(name: String, pattern: String)] = [
        ("a merge endpoint path", #"/merge(?![A-Za-z_\- ])"#),
        ("a merge GraphQL mutation", #"mergePullRequest|enablePullRequestAutoMerge|enableAutoMerge|disablePullRequestAutoMerge|AutoMerge"#),
        ("a GitLab merge call", #"accept_merge_request|merge_when_pipeline_succeeds|acceptMergeRequest"#),
        ("a merge method name", #"func\s+(merge|squash|rebase)(PullRequest|MergeRequest|Request)\w*"#),
    ]

    private static var sourceRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
    }

    private static func swiftFiles(under directory: URL) -> [URL] {
        let keys: [URLResourceKey] = [.isRegularFileKey]
        guard let walker = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: keys) else { return [] }
        return walker.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    @Test func sourceTreeIsFound() {
        #expect(Self.swiftFiles(under: Self.sourceRoot).count > 100)
    }

    @Test func noSourceFileContainsAMergeApiCall() async throws {
        let hits = try await BlockingWork.runThrowing {
            var found: [String] = []
            for file in Self.swiftFiles(under: Self.sourceRoot) {
                let text = try String(contentsOf: file, encoding: .utf8)
                for rule in Self.forbidden where text.range(of: rule.pattern, options: [.regularExpression, .caseInsensitive]) != nil {
                    found.append("\(file.lastPathComponent): \(rule.name)")
                }
            }
            return found
        }
        #expect(hits.isEmpty, "Beth never merges. Found: \(hits.joined(separator: "; "))")
    }

    @Test func codeHostClientsOnlyUseReadAndLabelMethods() throws {
        let directory = Self.sourceRoot.appendingPathComponent("BethCore/Tasks/CodeHost")
        let files = Self.swiftFiles(under: directory)
        #expect(!files.isEmpty)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            let writes = text.components(separatedBy: #"method: "PUT""#).count - 1
            let patches = text.components(separatedBy: #"method: "PATCH""#).count - 1
            let others = text.range(of: #"method:\s*"DELETE""#, options: .regularExpression)
            let allowedWrites = file.lastPathComponent == "GitLabClient.swift" && text.contains("add_labels") ? 1 : 0
            let allowedPatches = file.lastPathComponent == "GitHubClient+Notifications.swift" && text.contains("/notifications/threads/") ? 1 : 0
            #expect(writes == allowedWrites, "\(file.lastPathComponent)")
            #expect(patches == allowedPatches, "\(file.lastPathComponent)")
            #expect(others == nil, "\(file.lastPathComponent)")
            #expect(!text.contains("mutation"), "\(file.lastPathComponent)")
        }
    }

    @Test func connectorToolsCannotMerge() {
        for tool in ConnectorTools.all {
            #expect(!tool.name.lowercased().contains("merge"))
        }
    }

    @Test func theGitHubClientSendsNoMergeRequestWhateverItDoes() async throws {
        let transport = RecordingTaskTransport { request in
            let path = request.url?.absoluteString ?? ""
            if path.hasSuffix("/graphql") { return jsonResponse(CodeHostFixtures.githubGraphQl) }
            if path.contains("/notifications") { return jsonResponse("[]") }
            if path.contains("/issues?") { return jsonResponse(CodeHostFixtures.githubIssues) }
            return jsonResponse(CodeHostFixtures.githubUser)
        }
        let client = try GitHubClient(configuration: CodeHostConfiguration(baseUrl: "https://github.com", token: "test-token", transport: transport))
        let items = try await client.assignedItems()
        for item in items { try? await client.addLabel("in progress", to: item) }
        #expect(!transport.recorded.isEmpty)
        for request in transport.recorded {
            #expect(["GET", "POST"].contains(request.httpMethod ?? "GET"))
            #expect(request.url?.path.hasSuffix("/merge") == false)
            let body = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
            #expect(!body.contains("mutation"))
        }
    }
}
