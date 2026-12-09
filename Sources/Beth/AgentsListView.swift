import BethCore
import SwiftUI

struct AgentsListView: View {
    @Bindable var sessionsStore: SessionsStore
    @Bindable var appModel: AppModel
    @FocusState private var isSearchFocused: Bool

    private static let recentLimit = 100

    var body: some View {
        VStack(spacing: 0) {
            AgentsMonitoringOffNotice()
            searchField
            content
        }
        .navigationTitle("Agents")
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search sessions", text: $sessionsStore.searchText)
                .textFieldStyle(.plain)
                .focused($isSearchFocused)
        }
        .padding(8)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        .padding(8)
    }

    @ViewBuilder
    private var content: some View {
        let isSearching = !sessionsStore.searchText.trimmingCharacters(in: .whitespaces).isEmpty
        if !sessionsStore.hasLoaded {
            ProgressView("Reading sessions")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isSearching {
            let results = sessionsStore.search(sessionsStore.searchText)
            if results.isEmpty {
                ContentUnavailableView.search(text: sessionsStore.searchText)
            } else {
                List(selection: $appModel.selectedSessionId) {
                    rows(results.prefix(Self.recentLimit))
                }
            }
        } else if sessionsStore.history.isEmpty {
            ContentUnavailableView(
                "No sessions",
                systemImage: "sparkles",
                description: Text("No Claude Code conversations from the last 30 days were found.")
            )
        } else {
            sectionedList
        }
    }

    private var sectionedList: some View {
        let live = sessionsStore.liveSessions
        let needsYou = live.filter { $0.status.needsAttention || $0.status == .doneUnseen }
        let working = live.filter { $0.status == .working }
        let recent = sessionsStore.history.filter { snapshot in
            !needsYou.contains { $0.id == snapshot.id } && !working.contains { $0.id == snapshot.id }
        }
        return List(selection: $appModel.selectedSessionId) {
            if !needsYou.isEmpty {
                Section("Needs you") { rows(needsYou) }
            }
            if !working.isEmpty {
                Section("Working") { rows(working) }
            }
            Section("Recent") { rows(recent.prefix(Self.recentLimit)) }
        }
    }

    private func rows<Rows: RandomAccessCollection>(_ snapshots: Rows) -> some View where Rows.Element == SessionSnapshot {
        ForEach(snapshots) { snapshot in
            AgentRowView(snapshot: snapshot)
                .tag(snapshot.id)
        }
    }
}
