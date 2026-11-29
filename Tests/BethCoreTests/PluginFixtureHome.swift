import Foundation

@testable import BethCore

final class PluginFixtureHome {
    let home: String

    init() throws {
        let base = (NSTemporaryDirectory() as NSString).appendingPathComponent("beth-plugin-" + UUID().uuidString)
        try FileManager.default.createDirectory(atPath: base, withIntermediateDirectories: true)
        home = URL(fileURLWithPath: base).resolvingSymlinksInPath().path
    }

    deinit {
        try? FileManager.default.removeItem(atPath: home)
    }

    var config: ConfigDirectory { ConfigDirectory(path: home + "/.claude", label: "default", isDefault: true) }

    func write(_ text: String, to relative: String) throws {
        let path = home + "/" + relative
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try text.write(toFile: path, atomically: true, encoding: .utf8)
    }

    func installPlugin(name: String, marketplace: String = "demo-market", enabled: Bool = true) throws -> String {
        let root = home + "/.claude/plugins/cache/\(marketplace)/\(name)/1.0.0"
        try write("{}", to: ".claude/plugins/cache/\(marketplace)/\(name)/1.0.0/.keep")
        let entry = #"{"scope":"user","installPath":"\#(root)","version":"1.0.0","unknown":1}"#
        try write(
            #"{"version":2,"plugins":{"\#(name)@\#(marketplace)":[\#(entry)]}}"#, to: ".claude/plugins/installed_plugins.json")
        try write(#"{"enabledPlugins":{"\#(name)@\#(marketplace)":\#(enabled)}}"#, to: ".claude/settings.json")
        return root
    }
}
