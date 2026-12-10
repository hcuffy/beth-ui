import BethCore
import Foundation

@MainActor
enum VoiceCommandRunner {
    static func run(_ text: String, context: PaletteContext) {
        if handleReply(text, context: context) { return }
        let entries = PaletteEntryBuilder(context: context).entries()
        let language = VoiceCoordinator.shared.session.language
        switch VoiceCommandMatcher.decide(text, items: entries.map(\.item), language: language) {
        case .run(let item):
            guard let entry = entries.first(where: { $0.item.id == item.id }) else { return }
            entry.run()
            VoiceCoordinator.shared.announce(item.title)
        case .palette(let query, let selectedId):
            context.appModel.paletteSeed = PaletteSeed(query: query, selectedId: selectedId)
            context.appModel.isPaletteVisible = true
        }
    }

    private static func handleReply(_ text: String, context: PaletteContext) -> Bool {
        let coordinator = context.coordinator
        switch VoiceReplyParser.decide(text, targets: coordinator.replyTargets) {
        case .notAReply:
            return false
        case .reply(let targetId, let message):
            guard let snapshot = coordinator.sessionsStore.snapshot(id: targetId) else { return false }
            if let refusal = AgentReplyPolicy.refusal(for: message) {
                VoiceCoordinator.shared.announce(refusal)
            } else {
                context.appModel.pendingAgentReply = PendingAgentReply(
                    sessionId: targetId, paneId: snapshot.paneId ?? "", agentTitle: PaletteEntryBuilder.clean(snapshot.title),
                    detail: PaletteEntryBuilder.clean("\(snapshot.projectName) · \(snapshot.configLabel)"), message: message)
            }
        case .unknownAgent(let spoken):
            VoiceCoordinator.shared.announce(spoken.isEmpty ? "Beth did not hear which agent." : "No agent matches \"\(spoken)\".")
        case .ambiguous(let names):
            VoiceCoordinator.shared.announce(
                "More than one agent matches: \(names.prefix(3).map { PaletteEntryBuilder.clean($0) }.joined(separator: ", ")).")
        case .messageTooLong:
            VoiceCoordinator.shared.announce("That message is too long to send.")
        case .emptyMessage:
            VoiceCoordinator.shared.announce("Beth did not hear what to send.")
        }
        return true
    }
}
