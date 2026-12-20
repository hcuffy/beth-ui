import Foundation

public enum InsightRedactor {
    public static let hiddenMarker = "[hidden]"
    public static let maximumLength = 80
    public static let maximumKeyLength = 400

    public static func redact(_ text: String) -> String {
        truncated(hidingSecrets(text), to: maximumLength)
    }

    public static func redactKey(_ text: String) -> String {
        truncated(hidingSecrets(text), to: maximumKeyLength)
    }

    private static func hidingSecrets(_ text: String) -> String {
        let line = ControlCharacterSanitizer.singleLine(text)
        return line.split(separator: " ").map { redactWord(String($0)) }.joined(separator: " ")
    }

    private static func truncated(_ text: String, to length: Int) -> String {
        guard text.count > length else { return text }
        return String(text.prefix(length)).trimmingCharacters(in: .whitespaces)
    }

    private static func redactWord(_ word: String) -> String {
        if SecretDetector.isSecretLikeValue(word) { return hiddenMarker }
        guard word.contains("/") else { return word }
        let components = word.split(separator: "/", omittingEmptySubsequences: false).map { component -> String in
            let value = String(component)
            return SecretDetector.isSecretLikeValue(value) || InsightPathPolicy.isProtectedName(value) ? hiddenMarker : value
        }
        return components.joined(separator: "/")
    }
}
