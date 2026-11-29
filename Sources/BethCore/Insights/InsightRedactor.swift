import Foundation

public enum InsightRedactor {
    public static let hiddenMarker = "[hidden]"
    public static let maximumLength = 80

    public static func redact(_ text: String) -> String {
        let line = ControlCharacterSanitizer.singleLine(text)
        let words = line.split(separator: " ").map { redactWord(String($0)) }
        let joined = words.joined(separator: " ")
        guard joined.count > maximumLength else { return joined }
        return String(joined.prefix(maximumLength)).trimmingCharacters(in: .whitespaces)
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
