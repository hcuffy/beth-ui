import Foundation
import Testing

@testable import BethCore

struct CustomAccountsStorageTests {
    private func makeDirectory() -> String {
        NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)/Beth"
    }

    private func sampleAccount() -> CustomAccount {
        CustomAccount(
            id: UUID(), name: "Example",
            kind: .service(CustomServiceConfig(baseUrl: "https://api.example.com", authStyle: .bearer, tokenReference: "custom.x.token")))
    }

    @Test func missingFileLoadsEmpty() throws {
        let storage = CustomAccountsStorage(paths: BethSupportPaths(directory: makeDirectory()))
        #expect(try storage.load().isEmpty)
    }

    @Test func roundTripUsesStrictPermissions() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: (directory as NSString).deletingLastPathComponent) }
        let storage = CustomAccountsStorage(paths: BethSupportPaths(directory: directory))
        let account = sampleAccount()
        try storage.save([account])
        #expect(try storage.load() == [account])
        let directoryMode = try FileManager.default.attributesOfItem(atPath: directory)[.posixPermissions] as? Int
        let fileMode = try FileManager.default.attributesOfItem(atPath: directory + "/custom-accounts.json")[.posixPermissions] as? Int
        #expect(directoryMode == 0o700)
        #expect(fileMode == 0o600)
        #expect(!FileManager.default.fileExists(atPath: directory + "/custom-accounts.json.tmp"))
    }

    @Test func fileCarriesSchemaVersion() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: (directory as NSString).deletingLastPathComponent) }
        let storage = CustomAccountsStorage(paths: BethSupportPaths(directory: directory))
        try storage.save([])
        let text = try String(contentsOfFile: directory + "/custom-accounts.json", encoding: .utf8)
        #expect(text.contains("\"version\" : 1"))
    }

    @Test func newerVersionIsRefused() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: (directory as NSString).deletingLastPathComponent) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try "{\"version\": 99, \"accounts\": []}".write(toFile: directory + "/custom-accounts.json", atomically: true, encoding: .utf8)
        let storage = CustomAccountsStorage(paths: BethSupportPaths(directory: directory))
        #expect(throws: CustomAccountsError.unsupportedVersion(99)) { try storage.load() }
    }
}
