import BethCore
import SwiftUI

extension CheckStatus {
    var symbolName: String {
        switch self {
        case .pending: "clock"
        case .running: "arrow.triangle.2.circlepath"
        case .passed: "checkmark.circle.fill"
        case .failed: "xmark.octagon.fill"
        case .canceled: "slash.circle"
        }
    }

    var color: Color {
        switch self {
        case .pending: .secondary
        case .running: .blue
        case .passed: .green
        case .failed: .red
        case .canceled: .gray
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .pending: "Checks pending"
        case .running: "Checks running"
        case .passed: "Checks passed"
        case .failed: "Checks failed"
        case .canceled: "Checks canceled"
        }
    }
}

struct TaskSourceBadge: View {
    let source: TaskSource

    var body: some View {
        Text(source.displayName)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(.quaternary, in: .capsule)
    }
}

struct CheckStatusBadge: View {
    let item: WorkItem

    var body: some View {
        if item.isPullRequest {
            if let status = item.checkStatus {
                Image(systemName: status.symbolName)
                    .foregroundStyle(status.color)
                    .help(status.accessibilityLabel)
                    .accessibilityLabel(status.accessibilityLabel)
            } else {
                Image(systemName: "minus.circle")
                    .foregroundStyle(.secondary)
                    .help("No checks reported")
                    .accessibilityLabel("No checks reported")
            }
        }
    }
}
