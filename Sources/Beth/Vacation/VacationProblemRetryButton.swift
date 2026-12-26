import BethCore
import SwiftUI

struct VacationProblemRetryButton: View {
    let store: VacationStore

    var body: some View {
        if store.storageProblem == nil, hasProblem || store.mentionsNote != nil {
            Button("Check again") { store.retry() }
                .controlSize(.small)
                .tooltip("Tries again after you fix the Slack setup.")
        }
    }

    private var hasProblem: Bool {
        if case .problem = store.status { return true }
        return false
    }
}
