import BethCore
import SwiftUI

struct AgentConversationView: View {
    let snapshot: SessionSnapshot
    let opening: SessionSearchOpening?
    let scroller: ScrollViewProxy

    private enum LoadState {
        case loading
        case loaded([TranscriptMessage])
        case unavailable
    }

    @State private var loadState = LoadState.loading
    @State private var isExpanded: Bool

    init(snapshot: SessionSnapshot, opening: SessionSearchOpening?, scroller: ScrollViewProxy) {
        self.snapshot = snapshot
        self.opening = opening
        self.scroller = scroller
        _isExpanded = State(initialValue: opening != nil)
    }

    var body: some View {
        DisclosureGroup("Conversation", isExpanded: $isExpanded) {
            content
                .padding(.top, 8)
        }
        .font(.subheadline.weight(.semibold))
        .task(id: "\(snapshot.id)-\(isExpanded)-\(opening?.messageIndex ?? -1)") { await load() }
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
                    messageView(message, isMatch: opening?.messageIndex == index).id(index)
                }
            }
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
        guard isExpanded else { return }
        if !isLoaded {
            let path = snapshot.session.path
            let messages = await Task.detached(priority: .userInitiated) { TranscriptConversationReader.read(path: path) }.value
            loadState = messages.map { .loaded($0) } ?? .unavailable
        }
        guard let opening, case .loaded(let messages) = loadState, messages.indices.contains(opening.messageIndex) else { return }
        try? await Task.sleep(for: .milliseconds(80))
        scroller.scrollTo(opening.messageIndex, anchor: .center)
    }
}
