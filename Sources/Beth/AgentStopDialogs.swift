import BethCore
import SwiftUI

struct AgentStopDialogs: ViewModifier {
    let flow: SessionStopFlow

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                flow.pending.map(SessionStopFlow.confirmationTitle(for:)) ?? "Stop session?",
                isPresented: Binding(get: { flow.pending != nil }, set: { if !$0 { flow.cancel() } }),
                presenting: flow.pending
            ) { snapshot in
                Button("Stop session", role: .destructive) { Task { await flow.confirm(snapshot) } }
                Button("Cancel", role: .cancel) { flow.cancel() }
            } message: { snapshot in
                Text(SessionStopFlow.confirmationMessage(for: snapshot))
            }
            .alert(
                "Could not stop the session",
                isPresented: Binding(get: { flow.failureMessage != nil }, set: { if !$0 { flow.dismissFailure() } })
            ) {
                Button("OK") { flow.dismissFailure() }
            } message: {
                Text(flow.failureMessage ?? "")
            }
    }
}
