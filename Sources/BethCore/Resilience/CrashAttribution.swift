public struct CrashFrame: Equatable, Sendable {
    public var image: String
    public var symbol: String

    public init(image: String, symbol: String) {
        self.image = image
        self.symbol = symbol
    }
}

public enum CrashAttribution {
    private static let rules: [(prefix: String, feature: FeatureId)] = [
        ("Slack", .slack),
        ("VoiceControl", .voiceControl),
        ("SwiftTerm", .terminal),
        ("Terminal", .terminal),
        ("LocalProcess", .terminal),
        ("InsightT3SessionReader", .insights),
        ("libsqlite3", .insights),
        ("GlobalHotkeyHost", .hotkey),
        ("Connector", .connector),
        ("FileSystemWatcher", .projects),
        ("PathChangeWatcher", .sessions),
    ]
    private static let wrapperEndings = [" in ", " for ", " of "]

    public static func feature(for frames: [CrashFrame]) -> FeatureId? {
        frames.lazy.compactMap { feature(for: $0) }.first
    }

    private static func feature(for frame: CrashFrame) -> FeatureId? {
        let names = [frame.image] + declaringNames(of: frame.symbol)
        return rules.first { rule in names.contains { $0.hasPrefix(rule.prefix) } }?.feature
    }

    private static func declaringNames(of symbol: String) -> [String] {
        var name = Substring(symbol)
        for ending in wrapperEndings {
            if let range = name.range(of: ending, options: .backwards) { name = name[range.upperBound...] }
        }
        let path = name.prefix { $0 != "(" && $0 != "<" }
        let words = path.split(separator: " ").last ?? path
        return words.split(whereSeparator: { ".[-+".contains($0) }).map(String.init)
    }
}
