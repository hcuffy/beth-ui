import BethCore
import SwiftUI

extension ApprovalReview {
    init(projectsStore: ProjectsStore, path: String) {
        self.init(
            load: { await projectsStore.approvalRisk(path: path) },
            approve: { await projectsStore.approve(path: path, fingerprint: $0) })
    }
}

struct ApprovalBadgeView: View {
    let repositoryName: String
    let review: ApprovalReview
    @State private var isReviewing = false

    var body: some View {
        HStack(spacing: 8) {
            Label("This repo can run programs when git is used — review to approve", systemImage: "exclamationmark.shield.fill")
                .font(.caption)
                .foregroundStyle(.orange)
                .lineLimit(2)
            Button("Review…") { isReviewing = true }
                .controlSize(.small)
        }
        .sheet(isPresented: $isReviewing) {
            RepositoryApprovalSheet(repositoryName: repositoryName, review: review)
        }
    }
}
