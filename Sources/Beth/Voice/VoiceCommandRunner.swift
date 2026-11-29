import BethCore
import Foundation

@MainActor
enum VoiceCommandRunner {
    static func run(_ text: String, context: PaletteContext) {
        let entries = PaletteEntryBuilder(context: context).entries()
        switch VoiceCommandMatcher.decide(text, items: entries.map(\.item)) {
        case .run(let item):
            guard let entry = entries.first(where: { $0.item.id == item.id }) else { return }
            entry.run()
            VoiceCoordinator.shared.announce(item.title)
        case .palette(let query, let selectedId):
            context.appModel.paletteSeed = PaletteSeed(query: query, selectedId: selectedId)
            context.appModel.isPaletteVisible = true
        }
    }
}
