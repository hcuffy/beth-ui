import CryptoKit
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func privateKey() -> Curve25519.Signing.PrivateKey {
    guard let text = ProcessInfo.processInfo.environment["UPDATE_SIGNING_KEY"],
        let bytes = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
        let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: bytes)
    else { fail("Set UPDATE_SIGNING_KEY to the base64 private key.") }
    return key
}

func readFile(_ path: String) -> Data {
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe) else { fail("Cannot read \(path).") }
    return data
}

let arguments = Array(CommandLine.arguments.dropFirst())

switch arguments.first {
case "generate":
    let key = Curve25519.Signing.PrivateKey()
    print("public:  \(key.publicKey.rawRepresentation.base64EncodedString())")
    print("private: \(key.rawRepresentation.base64EncodedString())")
case "public":
    print(privateKey().publicKey.rawRepresentation.base64EncodedString())
case "sign" where arguments.count == 2:
    let signature = try privateKey().signature(for: readFile(arguments[1]))
    let output = arguments[1] + ".sig"
    do {
        try Data((signature.base64EncodedString() + "\n").utf8).write(to: URL(fileURLWithPath: output))
    } catch {
        fail("Cannot write \(output).")
    }
    print("Wrote \(output)")
case "verify" where arguments.count == 3:
    let signatureText = String(decoding: readFile(arguments[1] + ".sig"), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    guard let signature = Data(base64Encoded: signatureText), let keyBytes = Data(base64Encoded: arguments[2]),
        let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyBytes), key.isValidSignature(signature, for: readFile(arguments[1]))
    else { fail("Signature does not match.") }
    print("Signature matches.")
default:
    fail("Usage: swift scripts/updateSigning.swift generate | public | sign <file> | verify <file> <base64 public key>")
}
