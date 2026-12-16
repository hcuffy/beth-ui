import BethCore
import SwiftUI

struct SlackStatusView: View {
    let store: SlackStore
    @Bindable var settings: AppSettings
    let openSettings: () -> Void

    static let hintKey = "slack"

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            stateRow
            if let notice = store.readMarkNotice {
                Text(verbatim: ControlCharacterSanitizer.singleLine(notice))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            ForEach(store.problems, id: \.self) { problem in
                Label {
                    Text(verbatim: ControlCharacterSanitizer.singleLine(problem)).lineLimit(2)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .font(.callout)
                .foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var stateRow: some View {
        switch store.state {
        case .notConfigured:
            if !settings.dismissedTaskSourceHints.contains(Self.hintKey) {
                HStack(alignment: .firstTextBaseline) {
                    Button {
                        openSettings()
                    } label: {
                        Label("Slack is not set up. Open Settings → Accounts.", systemImage: Integration.slack.symbolName)
                    }
                    .buttonStyle(.link)
                    Spacer(minLength: 4)
                    Button {
                        settings.dismissedTaskSourceHints.insert(Self.hintKey)
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.borderless)
                    .tooltip("Hide this hint")
                    .accessibilityLabel("Hide the Slack setup hint")
                }
                .font(.callout)
            }
        case .loading:
            Label("Updating", systemImage: "arrow.triangle.2.circlepath")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .loaded:
            if let lastRefresh = store.lastRefresh {
                Text("Updated \(lastRefresh, format: .relative(presentation: .named))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        case .failed(let message):
            Label {
                Text(verbatim: "Slack: \(ControlCharacterSanitizer.singleLine(message))").lineLimit(2)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
            }
            .font(.callout)
            .foregroundStyle(.red)
        }
    }
}
