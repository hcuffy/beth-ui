import Foundation

public enum ControlCharacterSanitizer {
    private static let allowedScalars: Set<Unicode.Scalar> = ["\t", "\n"]

    public static func sanitized(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars where !isStripped(scalar) {
            result.append(scalar)
        }
        return String(result)
    }

    public static func singleLine(_ text: String) -> String {
        let flattened = text.map { $0.isNewline || $0 == "\t" ? " " : $0 }
        return sanitized(String(flattened)).trimmingCharacters(in: .whitespaces)
    }

    private static func isStripped(_ scalar: Unicode.Scalar) -> Bool {
        guard !allowedScalars.contains(scalar) else { return false }
        switch scalar.value {
        case 0x00...0x1F, 0x7F, 0x80...0x9F: return true
        default: return false
        }
    }
}
