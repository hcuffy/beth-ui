import BethCore
import SwiftUI

struct RepositoryApprovalSheet: View {
    let repositoryName: String
    let review: ApprovalReview
    @Environment(\.dismiss) private var dismiss
    @State private var risk: RepositoryRisk?
    @State private var isLoading = true
    @State private var didChange = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Approve \(repositoryName)?")
                .font(.headline)
            Text("These settings and files can run programs or change where git sends data. Approve only if you trust them.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if didChange {
                Label(
                    "They changed while you were looking, so nothing was approved. Check the new list.", systemImage: "exclamationmark.triangle.fill"
                )
                .font(.callout)
                .foregroundStyle(.orange)
            }
            findings
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Approve") { Task { await approve() } }
                    .disabled(risk == nil || isLoading)
            }
        }
        .padding(20)
        .frame(width: 520)
        .task { await load() }
    }

    @ViewBuilder
    private var findings: some View {
        if let risk {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(risk.findings) { finding in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(finding.title)
                                .font(.callout.monospaced().weight(.semibold))
                            Text(finding.detail)
                                .font(.callout.monospaced())
                        }
                        .textSelection(.enabled)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 240)
        } else if isLoading {
            ProgressView()
        } else {
            Text("Nothing to approve, or the repository could not be read.")
                .foregroundStyle(.secondary)
        }
    }

    private func load() async {
        isLoading = true
        risk = await review.load()
        isLoading = false
    }

    private func approve() async {
        guard let fingerprint = risk?.fingerprint else { return }
        isLoading = true
        if await review.approve(fingerprint) {
            dismiss()
            return
        }
        didChange = true
        await load()
    }
}
