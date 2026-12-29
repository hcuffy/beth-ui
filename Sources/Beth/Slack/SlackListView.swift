import BethCore
import SwiftUI

struct SlackListView: View {
    let coordinator: SlackCoordinator
    @Bindable var appModel: AppModel

    private var store: SlackStore { coordinator.store }

    var body: some View {
        VStack(spacing: 0) {
            headerRow
            FeatureFaultBanner(feature: .slack, actions: coordinator.faultActions)
            if presentation.showsStatus {
                SlackStatusView(store: store, settings: coordinator.settings) {
                    ActivationPolicy.bringToFront()
                    appModel.settingsTab = .accounts
                    appModel.selection = .settings
                }
            }
            content
        }
        .navigationTitle("Slack")
        .onAppear { store.viewerAppeared() }
        .onDisappear { store.viewerDisappeared() }
    }

    private var presentation: SlackListPresentation {
        SlackListPresentation(
            state: store.state, isFaultShown: store.supervisor.faultReport(for: .slack) != nil,
            hasItems: !store.conversations.isEmpty || !store.unreadMentions.isEmpty)
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            if presentation.showsHeadline {
                Text(store.totalUnread == 0 ? "No unread messages" : "\(store.totalUnread) unread")
                    .font(.headline)
            }
            Spacer()
            if store.isRefreshing {
                ProgressView().controlSize(.small)
            }
            Button {
                Task { await store.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .tooltip("Refresh (⌘R)")
            .accessibilityLabel("Refresh Slack")
            .keyboardShortcut("r", modifiers: .command)
            .disabled(store.isRefreshing)
        }
        .padding(8)
    }

    @ViewBuilder
    private var content: some View {
        if store.conversations.isEmpty && store.unreadMentions.isEmpty {
            emptyState
        } else {
            List(selection: $appModel.selectedSlackId) {
                if !store.conversations.isEmpty {
                    Section("Direct messages") {
                        ForEach(store.conversations) { conversation in
                            SlackConversationRowView(conversation: conversation).tag(conversation.id)
                        }
                    }
                }
                if !store.unreadMentions.isEmpty {
                    Section("Mentions") {
                        ForEach(store.unreadMentions) { mention in
                            SlackMentionRowView(mention: mention).tag(mention.id)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if store.isRefreshing && store.lastRefresh == nil {
            ProgressView("Loading Slack")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !presentation.showsEmptyState {
            Spacer()
        } else {
            ContentUnavailableView(
                SidebarSection.slack.emptyTitle, systemImage: SidebarSection.slack.symbolName,
                description: Text(SidebarSection.slack.emptyDescription))
        }
    }
}
