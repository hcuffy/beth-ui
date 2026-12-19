import BethCore
import SwiftUI

struct FocusProblemRetryButton: View {
    let store: FocusStore

    var body: some View {
        if case .problem = store.status {
            Button("Check again") { store.retry() }
                .controlSize(.small)
                .tooltip("Tries again after you fix the Slack setup.")
        }
    }
}
