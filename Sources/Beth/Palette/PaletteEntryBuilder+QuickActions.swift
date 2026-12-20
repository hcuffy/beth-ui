import BethCore
import Foundation

extension PaletteEntryBuilder {
    func quickActions() -> [PaletteEntry] {
        let state = PaletteQuickActionState(
            hasSlack: context.services.hasSlack, isFocusActive: context.focus.store.isActive,
            isMuted: context.settings.quietHours.isMuted(at: Date()), isInsightsEnabled: context.services.isInsightsEnabled)
        return PaletteQuickActions.actions(for: state).map { quick in
            action(ActionSpec(id: quick.id, title: quick.title, shortcut: nil, keywords: quick.keywords)) { run(quick.kind) }
        } + [dockIconEntry()]
    }

    private func dockIconEntry() -> PaletteEntry {
        action(ActionSpec(id: "dock-icon", title: "Toggle Dock icon", shortcut: nil, keywords: ["dock", "menu bar"])) {
            context.settings.showDockIcon.toggle()
            ActivationPolicy.apply()
        }
    }

    @MainActor
    private func run(_ kind: PaletteQuickAction.Kind) {
        switch kind {
        case .toggleFocus: context.focus.store.setEnabled(!context.focus.store.isEnabled)
        case .mute: context.settings.mutedUntil = MuteDuration.oneHour.end(from: Date())
        case .unmute: context.settings.mutedUntil = nil
        case .scanInsights: Task { await context.insightStore.scanNow() }
        }
    }
}
