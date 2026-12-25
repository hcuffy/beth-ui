import Foundation
import Testing

@testable import BethCore

struct VoiceRiskCoverageTests {
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../..").standardizedFileURL

    private func source(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appending(path: path), encoding: .utf8)
    }

    private func captures(_ pattern: String, in text: String) throws -> [String] {
        let expression = try NSRegularExpression(pattern: pattern)
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            Range(match.range(at: 1), in: text).map { String(text[$0]) }
        }
    }

    private func builderIds() throws -> [String] {
        let folder = "Sources/Beth/Palette"
        let files = try FileManager.default.contentsOfDirectory(atPath: Self.root.appending(path: folder).path)
            .filter { $0.hasPrefix("PaletteEntryBuilder") }
        return try files.flatMap { file in
            let text = try source("\(folder)/\(file)")
            let actions = try captures(#"ActionSpec\(\s*id: "([^"\\]+)""#, in: text).map { "action:\($0)" }
            let items = try captures(#"PaletteItem\(id: "([^"]+)""#, in: text).filter { !$0.hasPrefix("action:") }
            return actions + items
        }
    }

    @Test func everyBuilderIdHasATier() throws {
        let ids = try builderIds()
        #expect(ids.count > 8)
        for id in ids { #expect(PaletteVoicePolicy.risk(forItemId: id) != nil, "no voice tier for \(id)") }
    }

    @Test func everyQuickActionHasATier() {
        let states = [false, true].map {
            PaletteQuickActionState(hasSlack: true, isFocusActive: true, isMuted: $0, isInsightsEnabled: true)
        }
        for quick in states.flatMap(PaletteQuickActions.actions) {
            #expect(PaletteVoicePolicy.risk(forItemId: "action:\(quick.id)") != nil, "no voice tier for \(quick.id)")
        }
    }

    @Test func everySharedPaletteSourceHasATier() throws {
        let paths = ["Palette/McpPaletteEntries", "Palette/PluginPaletteEntries"]
        for path in paths {
            for id in try captures(#"PaletteItem\(id: "([^"]+)""#, in: source("Sources/BethCore/\(path).swift")) {
                #expect(PaletteVoicePolicy.risk(forItemId: id) != nil, "no voice tier for \(id)")
            }
        }
        for item in TimerPaletteEntries.items() { #expect(PaletteVoicePolicy.risk(forItemId: item.id) != nil) }
        #expect(PaletteVoicePolicy.risk(forItemId: PaletteAsk.itemId) == .screenOnly)
    }

    @Test func voiceNamesMatchTheAppEnums() throws {
        let sections = try captures(#"case (\w+)\n"#, in: source("Sources/Beth/SidebarSection.swift"))
        let tabs = try captures(#"case (\w+)\n"#, in: source("Sources/Beth/SettingsTab.swift"))
        #expect(sections == VoiceSection.allCases.map(\.rawValue))
        #expect(tabs == VoiceSettingsTab.allCases.map(\.rawValue))
    }
}
