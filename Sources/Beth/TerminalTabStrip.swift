import BethCore
import SwiftUI

struct TerminalTabStrip: View {
    let opener: TerminalOpener
    let theme: TerminalTheme

    private var store: TerminalSessionStore { opener.terminalStore }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(store.tabs) { tab in
                TerminalTabButton(tab: tab, isSelected: tab.id == store.selectedTabId, store: store)
            }
            Button {
                opener.openNewTab()
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderless)
            .tooltip("New terminal tab")
            .accessibilityLabel("New terminal tab")
            Spacer()
            Button {
                store.isDrawerVisible = false
            } label: {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.borderless)
            .tooltip("Hide terminal")
            .accessibilityLabel("Hide terminal")
        }
        .foregroundStyle(Color.primary.opacity(0.75))
        .padding(.horizontal, 8)
        .frame(height: 30)
        .background(theme.stripColor)
    }
}

struct TerminalTabButton: View {
    let tab: TerminalTab
    let isSelected: Bool
    let store: TerminalSessionStore

    var body: some View {
        HStack(spacing: 6) {
            Button {
                store.selectedTabId = tab.id
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 7, height: 7)
                        .accessibilityHidden(true)
                    Text(tab.title)
                        .font(.callout)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .tooltip(tab.tooltip)
            .accessibilityLabel("\(tab.title), \(tab.status?.accessibilityLabel ?? (tab.isProcessAlive ? "shell running" : "process ended"))")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            Button {
                store.requestCloseTab(id: tab.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Close tab")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(isSelected ? Color.primary.opacity(0.12) : Color.clear, in: .rect(cornerRadius: 6))
    }

    private var dotColor: Color {
        if let status = tab.status {
            return status.color
        }
        return tab.isProcessAlive ? Color.green.opacity(0.8) : Color.gray.opacity(0.5)
    }
}
