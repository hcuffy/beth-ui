import Foundation

public enum ConflictMarkers {
    public static func containsMarkers(in text: String) -> Bool {
        for line in text.split(omittingEmptySubsequences: true, whereSeparator: { $0 == "\n" || $0 == "\r\n" }) {
            if isMarker(line) {
                return true
            }
        }
        return false
    }

    private static func isMarker(_ line: Substring) -> Bool {
        let trimmed = line.hasSuffix("\r") ? line.dropLast() : line
        if trimmed == "=======" {
            return true
        }
        for marker in ["<<<<<<<", ">>>>>>>"] where trimmed.hasPrefix(marker) {
            let rest = trimmed.dropFirst(marker.count)
            if rest.isEmpty || rest.hasPrefix(" ") {
                return true
            }
        }
        return false
    }
}
