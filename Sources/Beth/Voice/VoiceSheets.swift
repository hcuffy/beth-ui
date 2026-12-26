import BethCore
import SwiftUI

struct VoiceSheets: ViewModifier {
    @Bindable var appModel: AppModel
    let coordinator: AgentCoordinator
    let tmetricStore: TMetricStore

    func body(content: Content) -> some View {
        content
            .sheet(item: $appModel.pendingAgentReply) { reply in
                AgentReplySheet(reply: reply, coordinator: coordinator, sendRequest: appModel.agentReplySendRequest) {
                    appModel.pendingAgentReply = nil
                }
            }
            .onChange(of: appModel.pendingAgentReply) {
                if appModel.pendingAgentReply == nil { VoiceCoordinator.shared.confirmations.cancelReply() }
            }
            .sheet(item: $appModel.timerRequest) { request in
                TimerRequestSheet(request: request, store: tmetricStore) { appModel.timerRequest = nil }
            }
            .sheet(isPresented: $appModel.isVoiceHelpVisible) {
                VoiceHelpView { appModel.isVoiceHelpVisible = false }
            }
    }
}
