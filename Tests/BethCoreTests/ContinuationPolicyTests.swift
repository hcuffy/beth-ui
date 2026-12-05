import Foundation
import Testing

struct ContinuationPolicyTests {
    private static let forbiddenName = "withChecked" + "ThrowingContinuation"

    private static var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private static func swiftFiles(under directory: URL) -> [URL] {
        guard let walker = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil) else { return [] }
        return walker.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    @Test func noSwiftFileUsesTheThrowingCheckedContinuation() async throws {
        let offenders = try await BlockingWork.runThrowing {
            var found: [String] = []
            for folder in ["Sources", "Tests"] {
                for file in Self.swiftFiles(under: Self.repositoryRoot.appendingPathComponent(folder)) {
                    if try String(contentsOf: file, encoding: .utf8).contains(Self.forbiddenName) { found.append(file.lastPathComponent) }
                }
            }
            return found
        }
        #expect(offenders.isEmpty, "Use withCheckedResultContinuation. Found: \(offenders.joined(separator: ", "))")
    }
}
