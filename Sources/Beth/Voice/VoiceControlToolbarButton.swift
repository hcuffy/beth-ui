import BethCore
import SwiftUI

struct VoiceControlToolbarButton: View {
    private var coordinator: VoiceControlCoordinator { VoiceControlCoordinator.shared }

    var body: some View {
        if coordinator.canToggle {
            if coordinator.mode.isOn {
                button.buttonStyle(.borderedProminent).tint(.red)
            } else {
                button
            }
        }
    }

    private var button: some View {
        Button {
            coordinator.mode.toggle()
        } label: {
            Label(coordinator.mode.isOn ? "Stop Voice Control" : "Start Voice Control", systemImage: coordinator.mode.isOn ? "mic.fill" : "waveform")
        }
        .tooltip(AppShortcut.voiceControl.tooltip)
    }
}
