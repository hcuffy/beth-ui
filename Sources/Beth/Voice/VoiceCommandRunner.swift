import BethCore
import Foundation

@MainActor
enum VoiceCommandRunner {
    static func run(_ text: String, context: PaletteContext) {
        let executor = VoiceActionExecutor(context: context)
        let language = VoiceCoordinator.shared.session.language
        if let control = VoiceGrammar.control(text, language: language) {
            executor.run(control)
            return
        }
        if handleReply(text, context: context) { return }
        let items = PaletteEntryBuilder(context: context).entries().map(\.item)
        switch VoiceGrammar.parse(text, items: items, language: language) {
        case .action(let action): executor.run(action)
        case .paletteItem(let item): executor.run(item)
        case .noMatch: VoiceCoordinator.shared.announce("Beth did not understand \"\(PaletteEntryBuilder.clean(text))\".")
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
                let appModel = context.appModel
                let handlers = VoiceConfirmationHandlers(
                    perform: { appModel.agentReplySendRequest += 1 }, cancel: { appModel.pendingAgentReply = nil })
                VoiceCoordinator.shared.confirmations.ask(
                    .agentReply(sessionId: targetId), effect: "Send this text to the agent.", handlers: handlers)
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
