import BethCore
import SwiftUI

struct TimerRequestSheet: View {
    let request: TimerRequest
    let store: TMetricStore
    let close: () -> Void
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch request {
            case .start: startContent
            case .stop: stopContent
            }
        }
        .padding(16)
        .frame(width: 380)
    }

    private var cleanNote: String {
        TimerNote.limited(note)
    }

    @ViewBuilder
    private var startContent: some View {
        Text("Start the TMetric timer?")
            .font(.headline)
        if store.timer != nil {
            Text("A timer is already running. Starting a new one stops it first.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        TextField("What are you working on?", text: $note)
            .textFieldStyle(.roundedBorder)
            .onSubmit(start)
        HStack {
            Spacer()
            Button("Cancel", action: close)
                .keyboardShortcut(.cancelAction)
            Button("Start", action: start)
                .keyboardShortcut(.defaultAction)
                .disabled(!TimerRequestPolicy.canStart(note: note))
        }
    }

    @ViewBuilder
    private var stopContent: some View {
        Text("Stop the TMetric timer?")
            .font(.headline)
        if store.timer == nil {
            Text("No timer is running.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        HStack {
            Spacer()
            Button("Cancel", action: close)
                .keyboardShortcut(.cancelAction)
            Button("Stop", role: .destructive) {
                close()
                Task { await store.stopTimer() }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!TimerRequestPolicy.canStop(isTimerRunning: store.timer != nil))
        }
    }

    private func start() {
        let text = cleanNote
        guard TimerRequestPolicy.canStart(note: text) else { return }
        close()
        Task { await store.startTimer(note: text) }
    }
}
