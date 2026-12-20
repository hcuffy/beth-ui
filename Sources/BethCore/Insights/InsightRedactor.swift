import Foundation

public enum InsightRedactor {
    public static let hiddenMarker = "[hidden]"
    public static let maximumLength = 80
    public static let maximumKeyLength = 400

    public static func redact(_ text: String) -> String {
        redact(text, configuration: InsightPrivacyGuard.current, session: InsightRedactionSession())
    }

    public static func redact(_ text: String, configuration: PrivacyGuardConfiguration, session: InsightRedactionSession) -> String {
        truncated(maskingPersonalData(hidingSecrets(text), configuration: configuration, session: session), to: maximumLength)
    }

    public static func redactKey(_ text: String) -> String {
        redactKey(text, configuration: InsightPrivacyGuard.current, session: InsightRedactionSession())
    }

    public static func redactKey(_ text: String, configuration: PrivacyGuardConfiguration, session: InsightRedactionSession) -> String {
        truncated(maskingPersonalData(hidingSecrets(text), configuration: configuration, session: session), to: maximumKeyLength)
    }

    private static func maskingPersonalData(_ text: String, configuration: PrivacyGuardConfiguration, session: InsightRedactionSession) -> String {
        InsightPIIRedactor(configuration: configuration).redact(text, session: session)
    }

    static func hidingSecrets(_ text: String) -> String {
        let line = ControlCharacterSanitizer.singleLine(text)
        let words = line.split(separator: " ").map(String.init).joined(separator: " ")
        let withoutAssignments = words.replacing(/([A-Za-z0-9_.\-]+)([=:])(?!\/\/)("[^"]*"?|'[^']*'?|[^\s"'`,;()\[\]{}<>]+)/) { match in
            let name = String(match.output.1)
            let separator = String(match.output.2)
            let value = String(match.output.3)
            guard SecretDetector.isSecretLikeName(name), separator == "=" || value.count >= 8 else { return String(match.output.0) }
            return name + separator + hiddenMarker
        }
        let withoutSchemes = withoutAssignments.replacing(/\b(?i:(bearer|basic|token))\s+([^\s"'`,;()\[\]{}<>]+)/) { match in
            let scheme = String(match.output.1)
            let credential = String(match.output.2)
            return isCredential(credential, scheme: scheme) ? "\(scheme) \(hiddenMarker)" : String(match.output.0)
        }
        return withoutSchemes.replacing(/[^\s"'`,;()\[\]{}<>]+/) { redactWord(String($0.output)) }
    }

    private static let edgePunctuation = CharacterSet(charactersIn: ".:!?")

    private static func isCredential(_ text: String, scheme: String) -> Bool {
        if SecretDetector.isSecretLikeValue(text) || (text.count >= 8 && text.contains(where: \.isNumber)) { return true }
        if scheme.lowercased() == "basic" { return isBasicPayload(text) }
        return text.count >= 16 && text.allSatisfy { $0.isLetter || $0.isNumber || "._~+/=-".contains($0) }
    }

    private static func isBasicPayload(_ text: String) -> Bool {
        guard text.count >= 8 else { return false }
        let padded = text + String(repeating: "=", count: (4 - text.count % 4) % 4)
        guard let data = Data(base64Encoded: padded) else { return false }
        return data.contains(UInt8(ascii: ":"))
    }

    private static func truncated(_ text: String, to length: Int) -> String {
        guard text.count > length else { return text }
        let cut = String(text.prefix(length)).replacing(/<[A-Z_0-9]*$/, with: "")
        return cut.trimmingCharacters(in: .whitespaces)
    }

    private static func redactWord(_ word: String) -> String {
        if let equals = word.firstIndex(of: "="), equals != word.startIndex {
            let name = String(word[..<equals])
            let value = String(word[word.index(after: equals)...])
            guard !value.isEmpty else { return word }
            return redactWord(name) + "=" + (SecretDetector.isSecretLikeName(name) ? hiddenMarker : redactWord(value))
        }
        if SecretDetector.isSecretLikeValue(word) { return hiddenMarker }
        if SecretDetector.isSecretLikeValue(word.trimmingCharacters(in: edgePunctuation)) { return hiddenMarker }
        guard word.contains("/") else { return word }
        let components = word.split(separator: "/", omittingEmptySubsequences: false).map { component -> String in
            let value = String(component)
            return SecretDetector.isSecretLikeValue(value) || InsightPathPolicy.isProtectedName(value) ? hiddenMarker : value
        }
        return components.joined(separator: "/")
    }
}
