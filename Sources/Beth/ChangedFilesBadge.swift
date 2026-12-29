import BethCore
import SwiftUI

struct ChangedFilesBadge: View {
    let text: String
    let count: Int

    var body: some View {
        Text(text)
            .foregroundStyle(.primary)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Color.orange.opacity(0.2), in: .capsule)
            .accessibilityLabel(CountPhrase.changedFiles(count))
    }
}
