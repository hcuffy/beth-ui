import BethCore
import SwiftUI

struct TaskSourceStatusView: View {
    let states: [TaskSource: TaskSourceState]
    @Bindable var settings: AppSettings
    let openSettings: () -> Void

    var body: some View {
        let visible = TaskSource.allCases.filter { isVisible($0) }
        if !visible.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(visible, id: \.self) { source in
                    row(for: source)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }

    private func isVisible(_ source: TaskSource) -> Bool {
        switch states[source] {
        case .notConfigured: !settings.dismissedTaskSourceHints.contains(source.rawValue)
        case .failed: true
        default: false
        }
    }

    @ViewBuilder
    private func row(for source: TaskSource) -> some View {
        switch states[source] {
        case .notConfigured:
            HStack(alignment: .firstTextBaseline) {
                Button {
                    openSettings()
                } label: {
                    Label("\(source.displayName) is not set up. Open Settings → Accounts.", systemImage: source.integration.symbolName)
                }
                .buttonStyle(.link)
                Spacer(minLength: 4)
                Button {
                    settings.dismissedTaskSourceHints.insert(source.rawValue)
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .tooltip("Hide this hint")
                .accessibilityLabel("Hide the \(source.displayName) setup hint")
            }
            .font(.callout)
        case .failed(let message):
            Label {
                Text(verbatim: "\(source.displayName): \(ControlCharacterSanitizer.singleLine(message))")
                    .lineLimit(2)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
            }
            .font(.callout)
            .foregroundStyle(.red)
        default:
            EmptyView()
        }
    }
}
