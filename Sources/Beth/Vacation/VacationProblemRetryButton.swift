import BethCore
import SwiftUI

struct VacationProblemRetryButton: View {
    let store: VacationStore

    var body: some View {
        if case .problem = store.status {
            Button("Check again") { store.retry() }
                .controlSize(.small)
                .tooltip("Tries again after you fix the Slack setup.")
        }
    }
}
