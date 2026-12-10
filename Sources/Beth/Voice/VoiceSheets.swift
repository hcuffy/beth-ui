import BethCore
import SwiftUI

struct VoiceSheets: ViewModifier {
    @Bindable var appModel: AppModel
    let coordinator: AgentCoordinator
    let tmetricStore: TMetricStore

    func body(content: Content) -> some View {
        content
            .sheet(item: $appModel.pendingAgentReply) { reply in
                AgentReplySheet(reply: reply, coordinator: coordinator) { appModel.pendingAgentReply = nil }
            }
            .sheet(item: $appModel.timerRequest) { request in
                TimerRequestSheet(request: request, store: tmetricStore) { appModel.timerRequest = nil }
            }
    }
}
