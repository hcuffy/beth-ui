import BethCore
import SwiftUI

struct VoiceHelpView: View {
    let close: () -> Void

    private var isGerman: Bool {
        VoiceControlCoordinator.shared.mode.session.language.languageCode == SpeechLanguage.german.languageCode
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What can I say")
                .font(.title2.bold())
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(VoiceHelpCatalog.groups) { group in
                        section(group)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Text("Say \"cancel\" or press Esc to close.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Close", action: close)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .frame(width: 420, height: 480)
    }

    private func section(_ group: VoiceHelpGroup) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: group.title)
                .font(.headline)
            Text(verbatim: group.detail)
                .font(.callout)
                .foregroundStyle(.secondary)
            ForEach(group.entries, id: \.english) { entry in
                Text(verbatim: isGerman ? entry.german : entry.english)
                    .textSelection(.enabled)
            }
        }
        .accessibilityElement(children: .contain)
    }
}
