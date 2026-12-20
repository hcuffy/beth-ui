import Foundation

enum PIIContactDetector {
    private static let fileExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "svg", "webp", "heic", "pdf", "txt", "md", "swift", "js", "ts", "json", "xml", "yaml", "yml", "css", "html",
        "plist", "zip", "mp4", "mov",
    ]

    static func numberMatches(in text: String) -> [PIIMatch] {
        socialSecurityMatches(in: text) + phoneMatches(in: text)
    }

    static func emailMatches(in text: String) -> [PIIMatch] {
        text.matches(of: /[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}/).compactMap { match in
            let value = String(text[match.range])
            guard let domainSuffix = value.split(separator: ".").last, !fileExtensions.contains(domainSuffix.lowercased()) else { return nil }
            return PIIMatch(range: match.range, kind: .emailAddress, canonicalValue: value.lowercased())
        }
    }

    private static func socialSecurityMatches(in text: String) -> [PIIMatch] {
        text.matches(of: /(\d{3})-(\d{2})-(\d{4})/).compactMap { match in
            let area = Int(match.output.1) ?? 0
            let group = Int(match.output.2) ?? 0
            let serial = Int(match.output.3) ?? 0
            guard area != 0, area != 666, area < 900, group != 0, serial != 0 else { return nil }
            guard PIIBoundary.isIsolatedNumber(match.range, in: text) else { return nil }
            return PIIMatch(range: match.range, kind: .usSocialSecurityNumber, canonicalValue: text[match.range].filter(\.isNumber))
        }
    }

    private static func phoneMatches(in text: String) -> [PIIMatch] {
        let international = text.matches(of: /\+[1-9](?:[ .()\-]{0,2}\d){7,14}/).filter { match in
            PIIBoundary.isIsolatedNumber(match.range, in: text) && text[match.range].filter(\.isNumber).count <= 15
        }
        let northAmerican = text.matches(of: /(?:\(([2-9]\d{2})\)\s?|([2-9]\d{2})[\-.])[2-9]\d{2}[\-.]\d{4}/).filter { match in
            PIIBoundary.isIsolatedNumber(match.range, in: text)
        }
        return (international.map(\.range) + northAmerican.map(\.range)).map { range in
            PIIMatch(range: range, kind: .phoneNumber, canonicalValue: text[range].filter(\.isNumber))
        }
    }
}
