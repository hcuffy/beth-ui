import BethCore
import SwiftUI

struct VacationActiveBanner: View {
    let coordinator: VacationCoordinator

    var body: some View {
        let store = coordinator.store
        if store.isEnabled {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "beach.umbrella.fill")
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)
                    Text(verbatim: message(store))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Turn off") { store.setEnabled(false) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tooltip("Stop answering Slack messages for you")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(.orange.opacity(0.12))
                .accessibilityElement(children: .contain)
                Divider()
            }
        }
    }

    private func message(_ store: VacationStore) -> String {
        guard let day = store.returnDateText else { return "Vacation Mode is on. Beth answers Slack messages and mentions for you." }
        return "Vacation Mode is on until \(day). Beth answers Slack messages and mentions for you."
    }
}
