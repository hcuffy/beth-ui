import BethCore
import SwiftUI

struct VoiceCapsuleView: View {
    let session: VoiceSession
    let confirmations: VoiceConfirmationController
    let actions: VoiceCapsuleActions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let card = confirmations.card {
                VoiceConfirmCard(confirmation: card, confirm: { actions.confirm(.click) }, cancel: actions.cancelConfirmation)
            }
            content
        }
        .padding(16)
        .frame(width: 420, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 20))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var content: some View {
        switch session.phase {
        case .idle:
            EmptyView()
        case .requestingPermission:
            status("Waiting for permission…", symbol: "hand.raised")
        case .blocked(let block):
            blocked(block)
        case .needsModel(let language):
            needsModel(language)
        case .installingModel(let language):
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Installing the \(language.title) speech model…")
            }
        case .preparing:
            status("Getting ready…", symbol: "mic")
        case .listening:
            listening
        case .finishing:
            status("Finishing…", symbol: "waveform")
        case .review(let text):
            review(text)
        case .notice(let text):
            message(text, symbol: "info.circle")
        case .failed(let text):
            message(text, symbol: "exclamationmark.triangle.fill")
        }
    }

    private func status(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
    }

    private var listening: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "mic.fill")
                    .foregroundStyle(.red)
                    .accessibilityHidden(true)
                LevelMeter(level: session.level, reduceMotion: reduceMotion)
                Button("Cancel", action: actions.close)
                    .buttonStyle(.borderless)
                Button("Done", action: actions.finish)
            }
            Text(session.transcript.isEmpty ? "Listening… release the key when you are done." : session.transcript)
                .foregroundStyle(session.transcript.isEmpty ? .secondary : .primary)
                .lineLimit(4)
                .accessibilityLabel(session.transcript.isEmpty ? "Listening" : "Heard: \(session.transcript)")
        }
    }

    private func review(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("You said")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(verbatim: text)
                .textSelection(.enabled)
            Text("Nothing was typed or run. Copy the text to use it.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Close", action: actions.close)
                Button("Copy", action: actions.copy)
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private func blocked(_ block: VoiceBlock) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label {
                Text("\(block.kind.title) is not available")
            } icon: {
                Image(systemName: "mic.slash.fill").foregroundStyle(.orange)
            }
            .font(.headline)
            Text(block.message)
            HStack {
                Spacer()
                Button("Close", action: actions.close)
                if block.canOpenSettings {
                    Button("Open System Settings") { actions.openSettings(block) }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    private func needsModel(_ language: SpeechLanguage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(VoiceError.modelNotInstalled(language).message)
            Text("Beth can install it. macOS downloads the model from Apple once, then speech recognition works offline.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Close", action: actions.close)
                Button("Install model", action: actions.installModel)
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private func message(_ text: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .accessibilityHidden(true)
            Text(verbatim: text)
            Spacer(minLength: 0)
            Button("Close", action: actions.close)
                .buttonStyle(.borderless)
        }
    }
}

struct LevelMeter: View {
    let level: Double
    let reduceMotion: Bool

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule()
                    .fill(.red.opacity(0.8))
                    .frame(width: max(6, proxy.size.width * level))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: level)
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}
