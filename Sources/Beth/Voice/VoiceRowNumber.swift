import SwiftUI

private struct VoiceRowNumber: ViewModifier {
    let number: Int?

    func body(content: Content) -> some View {
        HStack(spacing: 6) {
            if let number, VoiceControlCoordinator.shared.mode.isOn {
                Text(verbatim: "\(number)")
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(.quaternary, in: .capsule)
                    .accessibilityLabel("Item \(number)")
            }
            content
        }
    }
}

extension View {
    func voiceRowNumber(_ number: Int?) -> some View {
        modifier(VoiceRowNumber(number: number))
    }
}
