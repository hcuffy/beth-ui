import BethCore
import SwiftUI

struct VoiceConfirmCard: View {
    let confirmation: VoiceConfirmation
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: confirmation.title)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            if let detail = confirmation.detail {
                Text(verbatim: detail)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Say confirm or cancel. This closes after 15 seconds.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", action: cancel)
                Button("Confirm", action: confirm)
                    .buttonStyle(.borderedProminent)
            }
        }
        .accessibilityElement(children: .contain)
    }
}
