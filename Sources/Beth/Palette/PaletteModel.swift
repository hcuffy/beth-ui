import BethCore
import Foundation
import Observation

@MainActor
@Observable
final class PaletteModel {
    var query = "" {
        didSet { updateResults() }
    }
    private(set) var results: [PaletteEntry] = []
    private(set) var selectedIndex = 0
    private(set) var pendingAsk: PendingAsk?

    @ObservationIgnored private let context: PaletteContext
    @ObservationIgnored private let entries: [PaletteEntry]
    @ObservationIgnored private let dismiss: @MainActor (_ afterwards: (@MainActor () -> Void)?) -> Void

    init(context: PaletteContext, dismiss: @escaping @MainActor (_ afterwards: (@MainActor () -> Void)?) -> Void) {
        self.context = context
        self.dismiss = dismiss
        let hasTerminalTabs = context.opener.terminalStore.hasTabs
        entries = PaletteEntryBuilder(context: context).entries().filter { $0.item.isListed(hasTerminalTabs: hasTerminalTabs) }
        let seed = context.appModel.paletteSeed
        context.appModel.paletteSeed = nil
        if let seed { query = seed.query } else { updateResults() }
        if let selectedId = seed?.selectedId, let index = results.firstIndex(where: { $0.item.id == selectedId }) { selectedIndex = index }
    }

    var selectedEntry: PaletteEntry? {
        results.indices.contains(selectedIndex) ? results[selectedIndex] : nil
    }

    func move(by offset: Int) {
        guard !results.isEmpty else { return }
        selectedIndex = min(max(selectedIndex + offset, 0), results.count - 1)
    }

    func select(index: Int) {
        guard results.indices.contains(index) else { return }
        selectedIndex = index
    }

    func submit() {
        guard pendingAsk == nil, let entry = selectedEntry else { return }
        if entry.item.group == .ask {
            let prompt = PaletteAsk.prompt(for: query)
            pendingAsk = PendingAsk(prompt: prompt, directory: context.askDirectory)
            return
        }
        dismiss(entry.run)
    }

    func confirmAsk() {
        guard let pendingAsk else { return }
        let opener = context.opener
        let modelId = context.settings.modelId(for: .session)
        dismiss { opener.openClaude(in: pendingAsk.directory, modelId: modelId, prompt: pendingAsk.prompt) }
    }

    func cancelAsk() {
        pendingAsk = nil
    }

    func handleExit() {
        if pendingAsk != nil { cancelAsk() } else { dismiss(nil) }
    }

    private func updateResults() {
        let lookup = Dictionary(entries.map { ($0.item.id, $0) }, uniquingKeysWith: { first, _ in first })
        results = PaletteMatcher.results(entries.map(\.item), query: query).compactMap { item in
            if item.group == .ask { return PaletteEntry(item: item) {} }
            return lookup[item.id]
        }
        selectedIndex = 0
    }
}
