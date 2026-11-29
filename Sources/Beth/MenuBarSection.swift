import SwiftUI

struct MenuBarSection: View {
    let title: String
    let emptyText: String
    let items: [WaitingItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            if items.isEmpty {
                Text(emptyText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(items) { item in
                    Label {
                        Text(item.title)
                    } icon: {
                        Image(systemName: item.status.symbolName)
                            .accessibilityLabel(item.status.accessibilityLabel)
                    }
                }
            }
        }
    }
}
