import CryptoKit
import Foundation
import Testing

@testable import BethCore

struct UpdateSignatureVerifierTests {
    private func makeFile(_ content: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("beth-sig-\(UUID().uuidString).dmg")
        try Data(content.utf8).write(to: url)
        return url
    }

    @Test func acceptsAValidSignature() throws {
        let key = Curve25519.Signing.PrivateKey()
        let file = try makeFile("disk image")
        defer { try? FileManager.default.removeItem(at: file) }
        let signature = Data(try key.signature(for: Data("disk image".utf8)).base64EncodedString().utf8)
        try UpdateSignatureVerifier.verify(file: file, signature: signature, publicKey: key.publicKey.rawRepresentation)
    }

    @Test func rejectsChangedContent() throws {
        let key = Curve25519.Signing.PrivateKey()
        let file = try makeFile("changed")
        defer { try? FileManager.default.removeItem(at: file) }
        let signature = Data(try key.signature(for: Data("disk image".utf8)).base64EncodedString().utf8)
        #expect(throws: UpdateError.signatureInvalid) {
            try UpdateSignatureVerifier.verify(file: file, signature: signature, publicKey: key.publicKey.rawRepresentation)
        }
    }

    @Test func rejectsAnotherKeyAndGarbage() throws {
        let key = Curve25519.Signing.PrivateKey()
        let other = Curve25519.Signing.PrivateKey()
        let file = try makeFile("disk image")
        defer { try? FileManager.default.removeItem(at: file) }
        let signature = Data(try key.signature(for: Data("disk image".utf8)).base64EncodedString().utf8)
        #expect(throws: UpdateError.signatureInvalid) {
            try UpdateSignatureVerifier.verify(file: file, signature: signature, publicKey: other.publicKey.rawRepresentation)
        }
        #expect(throws: UpdateError.signatureInvalid) {
            try UpdateSignatureVerifier.verify(file: file, signature: Data("not base64".utf8), publicKey: key.publicKey.rawRepresentation)
        }
        #expect(throws: UpdateError.signatureInvalid) {
            try UpdateSignatureVerifier.verify(file: file, signature: signature, publicKey: Data(count: 5))
        }
    }
}
