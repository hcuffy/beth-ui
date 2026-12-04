import BethCore
import Foundation
import Security

enum SigningCertificateKeychain {
    static func identities(named name: String) -> [SecIdentity] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassIdentity,
            kSecMatchLimit as String: kSecMatchLimitAll,
            kSecReturnRef as String: true,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let found = result as? [SecIdentity] else { return [] }
        return found.filter { identity in
            var certificate: SecCertificate?
            guard SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess, let certificate else { return false }
            return (SecCertificateCopySubjectSummary(certificate) as String?) == name
        }
    }

    static func remove(named name: String) throws(UninstallSystemError) {
        for identity in identities(named: name) {
            var certificate: SecCertificate?
            var privateKey: SecKey?
            _ = SecIdentityCopyCertificate(identity, &certificate)
            _ = SecIdentityCopyPrivateKey(identity, &privateKey)
            if let certificate {
                _ = SecTrustSettingsRemoveTrustSettings(certificate, .user)
                try delete([kSecClass as String: kSecClassCertificate, kSecValueRef as String: certificate])
            }
            if let privateKey {
                try delete([kSecClass as String: kSecClassKey, kSecValueRef as String: privateKey])
            }
        }
    }

    private static func delete(_ query: [String: Any]) throws(UninstallSystemError) {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            let text = (SecCopyErrorMessageString(status, nil) as String?) ?? "Keychain error \(status)"
            throw .failed(text)
        }
    }
}
