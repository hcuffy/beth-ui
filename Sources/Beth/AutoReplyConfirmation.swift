import SwiftUI

struct AutoReplyConfirmation: View {
    let question: String
    let preview: String
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: question)
                .font(.callout.weight(.semibold))
            Text(verbatim: preview)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
            HStack {
                Spacer()
                Button("Cancel", action: cancel)
                Button("Turn on", action: confirm)
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.small)
        }
        .accessibilityElement(children: .contain)
    }
}
