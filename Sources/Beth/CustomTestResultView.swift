import BethCore
import SwiftUI

struct CustomTestResultView: View {
    let result: CustomTestResult

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(
                result.summary,
                systemImage: result.isSuccess ? "checkmark.circle.fill" : "xmark.octagon.fill"
            )
            .font(.callout)
            .foregroundStyle(result.isSuccess ? .green : .red)
            if let detail = result.detail {
                Text(detail)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(12)
            }
            Text(result.date.formatted(date: .abbreviated, time: .shortened))
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }
}
