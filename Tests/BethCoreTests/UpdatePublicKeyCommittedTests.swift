import CryptoKit
import Foundation
import Testing

@testable import BethCore

@Test func committedUpdatePublicKeyIsAValidEd25519Key() throws {
    let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    let text = try String(contentsOf: repositoryRoot.appending(path: "Resources/UpdatePublicKey.txt"), encoding: .utf8)
    let publicKey = try #require(Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)))

    #expect(publicKey.count == 32)
    #expect(throws: Never.self) { try Curve25519.Signing.PublicKey(rawRepresentation: publicKey) }
}
