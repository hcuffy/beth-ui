import Foundation

public struct PluginPaletteEntry: Equatable, Sendable {
    public let item: PaletteItem
    public let runnable: PluginRunnable
}

public enum PluginPaletteEntries {
    public static func entries(_ runnables: [PluginRunnable]) -> [PluginPaletteEntry] {
        runnables.map { runnable in
            let invocation = McpPaletteEntries.clean(runnable.invocation)
            let description = McpPaletteEntries.clean(runnable.description)
            let item = PaletteItem(id: "plugin:\(runnable.id)", title: "Run \(invocation)", group: .plugin)
                .adding(subtitle: description.isEmpty ? nil : description, keywords: ["plugin", "skill", "command", "slash", runnable.name])
            return PluginPaletteEntry(item: item, runnable: runnable)
        }
    }
}
