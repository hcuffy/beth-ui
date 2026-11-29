import BethCore
import SwiftUI

struct ConflictColumnsView: View {
    let model: ConflictResolverModel

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let session = model.session {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(session.chunks.indices, id: \.self) { index in
                                ConflictRowView(model: model, index: index)
                            }
                        }
                    }
                    .onChange(of: model.scrollRequest) {
                        guard let target = model.focusedChunk else { return }
                        withAnimation { proxy.scrollTo(target, anchor: .center) }
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            title(model.labels.ours, symbol: "arrow.right.circle")
            Color.clear.frame(width: ConflictMetrics.gutterWidth, height: 1)
            title("Result", symbol: "doc.text")
            Color.clear.frame(width: ConflictMetrics.gutterWidth, height: 1)
            title(model.labels.theirs, symbol: "arrow.left.circle")
        }
        .background(.bar)
    }

    private func title(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.callout.weight(.semibold))
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
