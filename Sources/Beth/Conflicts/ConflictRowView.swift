import BethCore
import SwiftUI

struct ConflictRowView: View {
    let model: ConflictResolverModel
    let index: Int

    var body: some View {
        if let session = model.session, session.chunks.indices.contains(index) {
            content(session: session)
        }
    }

    private func content(session: MergeSession) -> some View {
        let chunk = session.chunks[index]
        let result = session.resultLines(of: index)
        let proposal = session.proposals[index]
        let visibleLines = max(chunk.ours.count, chunk.theirs.count, proposal?.lines.count ?? result.count, 1)
        let height = CGFloat(visibleLines) * ConflictMetrics.lineHeight + (proposal == nil ? 4 : ConflictMetrics.proposalHeaderHeight + 4)
        return HStack(spacing: 0) {
            ConflictSideCell(lines: chunk.ours, style: ConflictPalette.sideStyle(chunk: chunk, side: .ours), side: .ours)
            gutter(chunk: chunk, side: .ours)
            resultCell(state: ResultCellState(session: session, chunk: chunk, proposal: proposal, result: result))
            gutter(chunk: chunk, side: .theirs)
            ConflictSideCell(lines: chunk.theirs, style: ConflictPalette.sideStyle(chunk: chunk, side: .theirs), side: .theirs)
        }
        .frame(height: height)
        .overlay(alignment: .top) {
            if model.focusedChunk == index {
                Rectangle()
                    .stroke(Color.accentColor.opacity(0.6), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .id(index)
    }

    private struct ResultCellState {
        let session: MergeSession
        let chunk: MergeChunk
        let proposal: AIProposal?
        let result: [String]
    }

    private func resultCell(state: ResultCellState) -> some View {
        let (session, chunk, proposal, result) = (state.session, state.chunk, state.proposal, state.result)
        let style = ConflictPalette.resultStyle(chunk: chunk, isResolved: session.isResolved(index), hasProposal: proposal != nil)
        return VStack(alignment: .leading, spacing: 0) {
            if let proposal {
                ConflictProposalHeader(model: model, index: index, explanation: proposal.explanation)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(proposal.lines.enumerated()), id: \.offset) { _, line in
                        Text(line.isEmpty ? " " : line)
                            .font(.callout.monospaced())
                            .lineLimit(1)
                            .frame(height: ConflictMetrics.lineHeight, alignment: .leading)
                    }
                }
                .padding(.horizontal, 6)
            } else {
                ConflictResultEditor(text: editorBinding(result: result), isEditable: !model.isSelectedResolved)
                    .padding(.vertical, 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background((style?.color ?? .clear).opacity(style == nil ? 0 : 0.12))
        .overlay(alignment: .leading) {
            if let style {
                Rectangle().fill(style.color).frame(width: 3)
            }
        }
    }

    private func editorBinding(result: [String]) -> Binding<String> {
        Binding {
            result.joined(separator: "\n")
        } set: { newValue in
            model.mutateSession { $0.edit(index, lines: TextLines.lines(fromEditor: newValue)) }
        }
    }

    @ViewBuilder
    private func gutter(chunk: MergeChunk, side: MergeSide) -> some View {
        VStack(spacing: 2) {
            if chunk.kind != .unchanged {
                let isOurs = side == .ours
                gutterButton(isOurs ? "»" : "«", help: isOurs ? "Accept the left side" : "Accept the right side") {
                    model.mutateSession { $0.resolve(index, as: isOurs ? .acceptOurs : .acceptTheirs) }
                }
                gutterButton("×", help: "Ignore this change") {
                    model.mutateSession { $0.resolve(index, as: .ignore) }
                }
                if chunk.kind == .conflict, isOurs {
                    Menu("⋯") {
                        Button("Ours, then theirs") { model.mutateSession { $0.resolve(index, as: .oursThenTheirs) } }
                        Button("Theirs, then ours") { model.mutateSession { $0.resolve(index, as: .theirsThenOurs) } }
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 24, height: 18)
                    .tooltip("Accept both")
                }
            }
        }
        .padding(.top, 2)
        .frame(width: ConflictMetrics.gutterWidth, alignment: .top)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.quaternary.opacity(0.3))
        .disabled(model.isSelectedResolved)
    }

    private func gutterButton(_ title: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.body.weight(.semibold))
                .frame(width: 24, height: 18)
        }
        .buttonStyle(.borderless)
        .tooltip(help)
        .accessibilityLabel(help)
    }
}

struct ConflictSideCell: View {
    let lines: [String]
    let style: ConflictMarkerStyle?
    let side: MergeSide

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line.isEmpty ? " " : line)
                    .font(.callout.monospaced())
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(height: ConflictMetrics.lineHeight, alignment: .leading)
            }
        }
        .padding(.vertical, 2)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background((style?.color ?? .clear).opacity(style == nil ? 0 : 0.16))
        .overlay(alignment: side == .ours ? .trailing : .leading) {
            if let style {
                Text(style.symbol)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(style.color)
                    .padding(.horizontal, 3)
            }
        }
        .textSelection(.enabled)
    }
}

struct ConflictProposalHeader: View {
    let model: ConflictResolverModel
    let index: Int
    let explanation: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Label("AI", systemImage: "sparkles")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(ConflictPalette.aiColor)
                Spacer()
                Button("Accept") { model.mutateSession { $0.acceptProposal(index) } }
                Button("Reject") { model.mutateSession { $0.rejectProposal(index) } }
            }
            .controlSize(.small)
            .disabled(model.isSelectedResolved)
            Text(explanation)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
        .frame(height: ConflictMetrics.proposalHeaderHeight, alignment: .top)
    }
}
