import BethCore
import Foundation

@MainActor
enum VoiceCommandRunner {
    typealias Completion = @MainActor (_ matched: String?) -> Void

    static func run(_ text: String, context: PaletteContext, completion: @escaping Completion = { _ in }) {
        let executor = VoiceActionExecutor(context: context)
        let language = VoiceCoordinator.shared.session.language
        if let control = VoiceGrammar.control(text, language: language) {
            if VoiceWindowPolicy.needsWindow(for: control) { context.reveal() }
            executor.run(control) { completion(PaletteEntryBuilder.clean(text)) }
            return
        }
        if let isMatched = handleReply(text, context: context) {
            if isMatched { context.reveal() }
            completion(isMatched ? "Reply to an agent" : nil)
            return
        }
        let items = PaletteEntryBuilder(context: context).entries().map(\.item)
        switch VoiceGrammar.parse(text, items: items, language: language) {
        case .action(let action):
            if VoiceWindowPolicy.needsWindow(for: action) { context.reveal() }
            executor.run(action) { completion(PaletteEntryBuilder.clean(text)) }
        case .paletteItem(let item):
            if VoiceWindowPolicy.needsWindow(forItemId: item.id) { context.reveal() }
            executor.run(item)
            completion(PaletteEntryBuilder.clean(item.title))
        case .noMatch:
            VoiceCoordinator.shared.session.announce("Beth did not understand \"\(PaletteEntryBuilder.clean(text))\".")
            completion(nil)
        }
    }

    private static func handleReply(_ text: String, context: PaletteContext) -> Bool? {
        let coordinator = context.coordinator
        switch VoiceReplyParser.decide(text, targets: coordinator.replyTargets) {
        case .notAReply:
            return nil
        case .reply(let targetId, let message):
            guard let snapshot = coordinator.sessionsStore.snapshot(id: targetId) else { return nil }
            let ambiguity = snapshot.isPaneAmbiguous ? PanePolicy.replyRefusal(for: snapshot, paneId: "") : nil
            if let refusal = ambiguity ?? AgentReplyPolicy.refusal(for: message) {
                VoiceCoordinator.shared.announce(refusal)
            } else {
                let reply = PendingAgentReply(
                    sessionId: targetId, paneId: snapshot.paneId ?? "", agentTitle: PaletteEntryBuilder.clean(snapshot.title),
                    detail: PaletteEntryBuilder.clean("\(snapshot.projectName) · \(snapshot.configLabel)"), message: message)
                context.appModel.pendingAgentReply = reply
                let appModel = context.appModel
                let handlers = VoiceConfirmationHandlers(
                    perform: { appModel.agentReplySendRequest += 1 }, cancel: { appModel.pendingAgentReply = nil })
                VoiceCoordinator.shared.confirmations.ask(
                    .agentReply(sessionId: targetId, target: "\(reply.agentTitle) (\(reply.detail))", message: reply.message),
                    effect: "Send this text to the agent.", handlers: handlers)
            }
        case .unknownAgent(let spoken):
            VoiceCoordinator.shared.session.announce(spoken.isEmpty ? "Beth did not hear which agent." : "No agent matches \"\(spoken)\".")
        case .ambiguous(let names):
            VoiceCoordinator.shared.announce(
                "More than one agent matches: \(names.prefix(3).map { PaletteEntryBuilder.clean($0) }.joined(separator: ", ")).")
        case .messageTooLong:
            VoiceCoordinator.shared.announce("That message is too long to send.")
        case .emptyMessage:
            VoiceCoordinator.shared.announce("Beth did not hear what to send.")
        }
        if case .reply = VoiceReplyParser.decide(text, targets: coordinator.replyTargets) { return true }
        return false
    }
}
