import AppKit
import BethCore
import SwiftUI

extension KeyEquivalent {
    static let functionSeven = KeyEquivalent(Character(UnicodeScalar(0xF70A) ?? " "))
}

struct ConflictToolbarContent: ToolbarContent {
    let model: ConflictResolverModel

    private var isMergeable: Bool { model.document?.isMergeable == true }
    private var isEditable: Bool { isMergeable && !model.isSelectedResolved }

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button("Apply non-conflicting", systemImage: "wand.and.stars") { model.mutateSession { $0.applyNonConflicting() } }
                .disabled(!isEditable || (model.session?.pendingNonConflictingIndexes.isEmpty ?? true))
                .tooltip("Apply all non-conflicting changes")
            Button("Accept Left", systemImage: "arrow.right.to.line") { model.mutateSession { $0.acceptWholeFile(.ours) } }
                .disabled(!isEditable)
                .tooltip("Use the left side for the whole file")
            Button("Accept Right", systemImage: "arrow.left.to.line") { model.mutateSession { $0.acceptWholeFile(.theirs) } }
                .disabled(!isEditable)
                .tooltip("Use the right side for the whole file")
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button("Previous conflict", systemImage: "chevron.up") { model.goToPreviousConflict() }
                .keyboardShortcut(.functionSeven, modifiers: .shift)
                .disabled(model.unresolvedCount == 0)
                .tooltip("Previous conflict (⇧F7, ⌘↑)")
            Button("Next conflict", systemImage: "chevron.down") { model.goToNextConflict() }
                .keyboardShortcut(.functionSeven, modifiers: [])
                .disabled(model.unresolvedCount == 0)
                .tooltip("Next conflict (F7, ⌘↓)")
            Text(counterText)
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
            hiddenShortcuts
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button("Undo", systemImage: "arrow.uturn.backward") { model.mutateSession { $0.undo() } }
                .disabled(!isEditable || !(model.session?.canUndo ?? false))
                .tooltip("Undo the last resolution")
            aiControls
        }
    }

    private var counterText: String {
        guard isMergeable else { return "" }
        let count = model.unresolvedCount
        return count == 1 ? "1 conflict left" : "\(count) conflicts left"
    }

    private var hiddenShortcuts: some View {
        Group {
            Button("Next conflict") { model.goToNextConflict() }
                .keyboardShortcut(.downArrow, modifiers: .command)
            Button("Previous conflict") { model.goToPreviousConflict() }
                .keyboardShortcut(.upArrow, modifiers: .command)
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var aiControls: some View {
        if model.aiState == .running {
            ProgressView()
                .controlSize(.small)
            Button("Cancel") { model.cancelAiResolve() }
        } else {
            Button("AI resolve", systemImage: "sparkles") {
                model.requestAiResolve()
            }
            .disabled(!model.isAiAvailable)
            .tooltip(model.isAiAvailable ? "Ask Claude for proposals for the open conflicts" : "AI resolve is off or there is nothing to resolve")
        }
        if let session = model.session, !session.proposals.isEmpty {
            Button("Accept all AI proposals") { model.mutateSession { $0.acceptAllProposals() } }
                .disabled(!isEditable)
        }
    }
}
