import CryptoKit
import Foundation

public enum UpdateSignatureVerifier {
    public static func verify(file: URL, signature: Data, publicKey: Data) throws(UpdateError) {
        let text = String(decoding: signature, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let signatureBytes = Data(base64Encoded: text), signatureBytes.count == 64 else { throw .signatureInvalid }
        guard let key = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKey) else { throw .signatureInvalid }
        guard let content = try? Data(contentsOf: file, options: .mappedIfSafe) else {
            throw .stagingFailed("The download could not be read.")
        }
        guard key.isValidSignature(signatureBytes, for: content) else { throw .signatureInvalid }
    }
}
