import SwiftUI

struct OfferBannerAction {
    let title: LocalizedStringKey
    let tooltip: String
    let perform: () -> Void

    init(_ title: LocalizedStringKey, tooltip: String, perform: @escaping () -> Void) {
        self.title = title
        self.tooltip = tooltip
        self.perform = perform
    }
}

struct OfferBanner: View {
    let symbol: String
    let message: String
    let primary: OfferBannerAction
    let secondary: OfferBannerAction

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: symbol)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(LocalizedStringKey(message))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) {
                    Button(primary.title, action: primary.perform)
                        .buttonStyle(.bordered)
                        .tooltip(primary.tooltip)
                    Button(secondary.title, action: secondary.perform)
                        .buttonStyle(.borderless)
                        .tooltip(secondary.tooltip)
                }
                .controlSize(.small)
                .fixedSize()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .accessibilityElement(children: .contain)
            Divider()
        }
    }
}
