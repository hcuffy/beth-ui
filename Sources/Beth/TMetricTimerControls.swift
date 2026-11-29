import BethCore
import SwiftUI

struct TMetricTimerControls: View {
    let store: TMetricStore
    var isCompact = false
    @State private var isAskingForNote = false
    @State private var isConfirmingStop = false
    @State private var note = ""

    private static let noteLimit = 200

    var body: some View {
        HStack(spacing: 8) {
            if store.timer != nil {
                stopControl
            } else if store.hasLoadedTimer {
                startControl
            }
        }
        .controlSize(isCompact ? .small : .regular)
    }

    @ViewBuilder
    private var stopControl: some View {
        if isConfirmingStop {
            Text("Stop the timer?")
                .font(.callout)
            Button("Stop", role: .destructive) {
                isConfirmingStop = false
                Task { await store.stopTimer() }
            }
            Button("Cancel") { isConfirmingStop = false }
        } else {
            Button("Stop") { isConfirmingStop = true }
                .accessibilityLabel("Stop timer")
        }
    }

    private var startControl: some View {
        Button("Start") { isAskingForNote = true }
            .accessibilityLabel("Start timer")
            .popover(isPresented: $isAskingForNote) { notePopover }
    }

    private var notePopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What are you working on?")
                .font(.headline)
            TextField("Note", text: $note)
                .textFieldStyle(.roundedBorder)
                .frame(width: 260)
                .onSubmit(start)
            HStack {
                Spacer()
                Button("Cancel") { isAskingForNote = false }
                    .keyboardShortcut(.cancelAction)
                Button("Start", action: start)
                    .keyboardShortcut(.defaultAction)
                    .disabled(cleanNote.isEmpty)
            }
        }
        .padding(14)
    }

    private var cleanNote: String {
        String(ControlCharacterSanitizer.singleLine(note).prefix(Self.noteLimit))
    }

    private func start() {
        let text = cleanNote
        guard !text.isEmpty else { return }
        isAskingForNote = false
        note = ""
        Task { await store.startTimer(note: text) }
    }
}
