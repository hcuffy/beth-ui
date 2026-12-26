import BethCore
import SwiftUI

struct VoiceControlHudView: View {
    let mode: VoiceControlMode
    let confirmations: VoiceConfirmationController
    let stop: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var state: VoiceControlState { mode.session.state }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(statusText, systemImage: statusSymbol)
                .font(.headline)
                .foregroundStyle(state.isCapturing ? .red : .primary)
                .fixedSize(horizontal: false, vertical: true)
            LevelMeter(level: mode.session.level, reduceMotion: reduceMotion)
            Text(verbatim: heardText)
                .lineLimit(3)
                .accessibilityLabel("Heard: \(heardText)")
            Text(verbatim: mode.matched)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer(minLength: 0)
            HStack {
                if confirmations.isPending {
                    Button("Cancel") { confirmations.handle(.cancel) }
                } else if confirmations.canUndo {
                    Button("Undo") { _ = confirmations.undo() }
                }
                Spacer()
                Button(mode.isOn ? "Stop" : "Close", action: stop)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(14)
        .frame(width: 340, height: 180, alignment: .topLeading)
    }

    private var heardText: String {
        mode.session.transcript.isEmpty ? mode.heard : mode.session.transcript
    }

    private var statusText: String {
        switch state {
        case .off: "Off"
        case .starting: "Starting…"
        case .listening: "Listening"
        case .hearing: "Hearing you"
        case .deciding: "Working…"
        case .confirming: "Say confirm or cancel"
        case .suspended(.pushToTalk): "Paused for push-to-talk"
        case .suspended(.speaking): "Paused while Beth speaks"
        case .failed(let error): error.message
        }
    }

    private var statusSymbol: String {
        switch state {
        case .off, .suspended: "mic.slash"
        case .failed: "exclamationmark.triangle.fill"
        case .starting, .listening, .hearing, .deciding, .confirming: "mic.fill"
        }
    }
}
