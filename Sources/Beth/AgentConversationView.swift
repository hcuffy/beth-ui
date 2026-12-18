import BethCore
import SwiftUI

struct AgentConversationView: View {
    let snapshot: SessionSnapshot
    let opening: SessionSearchOpening?
    @Binding var scrollPosition: Int?

    private enum LoadState {
        case loading
        case loaded([TranscriptMessage])
        case unavailable
    }

    private struct LoadKey: Hashable {
        let sessionId: String
        let isExpanded: Bool
        let target: Int?
    }

    @State private var loadState = LoadState.loading
    @State private var focus = ConversationFocus()

    var body: some View {
        DisclosureGroup("Conversation", isExpanded: $focus.isExpanded) {
            content
                .padding(.top, 8)
        }
        .font(.subheadline.weight(.semibold))
        .onChange(of: opening, initial: true) { focus.open(messageIndex: opening?.messageIndex) }
        .task(id: LoadKey(sessionId: snapshot.id, isExpanded: focus.isExpanded, target: focus.pendingTarget)) { await load() }
    }

    @ViewBuilder
    private var content: some View {
        switch loadState {
        case .loading:
            ProgressView().controlSize(.small)
        case .unavailable:
            VStack(alignment: .leading, spacing: 6) {
                Text("The transcript file is no longer available.")
                    .foregroundStyle(.secondary)
                if let snippet = opening?.snippet {
                    Text(HighlightedText.attributed(snippet.text, ranges: snippet.highlights))
                }
            }
            .font(.callout)
        case .loaded(let messages):
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(Array(messages.enumerated()), id: \.offset) { index, message in
                    messageView(message, isMatch: opening?.messageIndex == index)
                }
            }
            .scrollTargetLayout()
        }
    }

    private func messageView(_ message: TranscriptMessage, isMatch: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(message.role == .user ? "You" : "Claude")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(HighlightedText.attributed(message.text, ranges: SearchText.highlightRanges(of: opening?.words ?? [], in: message.text)))
                .font(.callout)
                .textSelection(.enabled)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isMatch ? Color.accentColor.opacity(0.12) : Color.clear, in: .rect(cornerRadius: 8))
    }

    private var isLoaded: Bool {
        if case .loaded = loadState { return true }
        return false
    }

    private func load() async {
        guard focus.isExpanded else { return }
        if !isLoaded {
            let path = snapshot.session.path
            let messages = await Task.detached(priority: .userInitiated) { TranscriptConversationReader.read(path: path) }.value
            loadState = messages.map { .loaded($0) } ?? .unavailable
        }
        guard case .loaded(let messages) = loadState, let target = focus.target(messageCount: messages.count) else { return }
        scrollPosition = nil
        await Task.yield()
        scrollPosition = target
        focus.didScroll()
    }
}
