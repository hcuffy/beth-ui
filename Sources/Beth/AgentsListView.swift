import BethCore
import SwiftUI

struct AgentsListView: View {
    let coordinator: AgentCoordinator
    @Bindable var appModel: AppModel
    @FocusState private var isSearchFocused: Bool

    private static let recentLimit = 100

    private struct SearchTrigger: Hashable {
        let query: String
        let sessionCount: Int
    }

    private var sessionsStore: SessionsStore { coordinator.sessionsStore }
    private var searchModel: SessionSearchModel { coordinator.searchModel }

    var body: some View {
        VStack(spacing: 0) {
            AgentsMonitoringOffNotice()
            searchField
            content
        }
        .navigationTitle("Agents")
        .task(id: SearchTrigger(query: sessionsStore.searchText, sessionCount: sessionsStore.history.count)) {
            await searchModel.run(query: sessionsStore.searchText, in: sessionsStore.history)
        }
        .onChange(of: appModel.selectedSessionId) { updateOpening() }
        .onChange(of: searchModel.results) { updateOpening() }
        .onChange(of: sessionsStore.searchText) { updateOpening() }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search sessions and conversations", text: Binding(get: { sessionsStore.searchText }, set: { sessionsStore.searchText = $0 }))
                .textFieldStyle(.plain)
                .focused($isSearchFocused)
            if searchModel.isSearching {
                ProgressView().controlSize(.small)
            }
        }
        .padding(8)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        .padding(8)
    }

    private var currentResults: SessionSearchResults {
        let query = sessionsStore.searchText
        if let results = searchModel.results, results.query == query { return results }
        return searchModel.titleHits(query: query, in: sessionsStore.history)
    }

    @ViewBuilder
    private var content: some View {
        let isSearching = !SearchText.words(in: sessionsStore.searchText).isEmpty
        if !sessionsStore.hasLoaded {
            ProgressView("Reading sessions")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isSearching {
            searchResults(currentResults)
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

    @ViewBuilder
    private func searchResults(_ results: SessionSearchResults) -> some View {
        let snapshots = results.hits.compactMap { sessionsStore.snapshot(id: $0.sessionId) }
        if snapshots.isEmpty, searchModel.isSearching {
            ProgressView("Searching conversations")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if snapshots.isEmpty {
            ContentUnavailableView.search(text: sessionsStore.searchText)
        } else {
            List(selection: $appModel.selectedSessionId) {
                Section {
                    rows(snapshots.prefix(Self.recentLimit), hits: results)
                } footer: {
                    if snapshots.count > Self.recentLimit {
                        Text("Showing the first \(Self.recentLimit) of \(snapshots.count) matches. Type more words to narrow the search.")
                    }
                }
            }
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

    private func rows<Rows: RandomAccessCollection>(_ snapshots: Rows, hits: SessionSearchResults? = nil) -> some View
    where Rows.Element == SessionSnapshot {
        ForEach(snapshots) { snapshot in
            AgentRowView(snapshot: snapshot, hit: hits?.hit(sessionId: snapshot.id))
                .tag(snapshot.id)
                .contextMenu {
                    if snapshot.isLive {
                        AgentStopButton(snapshot: snapshot, flow: coordinator.stopFlow)
                    }
                }
        }
    }

    private func updateOpening() {
        let results = currentResults
        guard let sessionId = appModel.selectedSessionId, let hit = results.hit(sessionId: sessionId),
            case .conversation(let messageIndex, _) = hit.location
        else {
            appModel.searchOpening = nil
            return
        }
        appModel.searchOpening = SessionSearchOpening(sessionId: sessionId, messageIndex: messageIndex, words: results.words, snippet: hit.snippet)
    }
}
