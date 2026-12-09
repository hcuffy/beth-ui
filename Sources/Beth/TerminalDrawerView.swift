import BethCore
import SwiftUI

struct TerminalDrawerView: View {
    let opener: TerminalOpener
    let registry: TerminalViewRegistry
    let maximumHeight: Double
    @State private var dragStartHeight: Double?
    @Environment(\.colorScheme) private var systemColorScheme

    private var store: TerminalSessionStore { opener.terminalStore }

    private var theme: TerminalTheme {
        TerminalTheme(style: registry.display.terminalStyle(systemIsDark: systemColorScheme == .dark))
    }

    var body: some View {
        VStack(spacing: 0) {
            handle
            TerminalTabStrip(opener: opener, theme: theme)
            TerminalContainerView(registry: registry, tab: store.selectedTab, theme: theme)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(theme.backgroundColor)
        }
        .frame(height: min(store.drawerHeight, max(maximumHeight, TerminalSessionStore.minimumDrawerHeight)))
        .environment(\.colorScheme, theme.colorScheme)
    }

    private var handle: some View {
        Rectangle()
            .fill(theme.stripColor)
            .frame(height: 6)
            .overlay(Divider(), alignment: .top)
            .contentShape(.rect)
            .onHover { isHovering in
                if isHovering {
                    NSCursor.resizeUpDown.push()
                } else {
                    NSCursor.pop()
                }
            }
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let start = dragStartHeight ?? store.drawerHeight
                        dragStartHeight = start
                        store.drawerHeight = min(max(start - value.translation.height, TerminalSessionStore.minimumDrawerHeight), maximumHeight)
                    }
                    .onEnded { _ in
                        dragStartHeight = nil
                    }
            )
            .accessibilityLabel("Resize terminal")
    }
}
