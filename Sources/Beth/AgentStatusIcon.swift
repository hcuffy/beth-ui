import BethCore
import SwiftUI

struct AgentStatusIcon: View {
    let status: AgentStatus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: status.symbolName)
            .foregroundStyle(status.color)
            .symbolEffect(.pulse, options: .repeating, isActive: status == .working && !reduceMotion)
            .accessibilityLabel(status.accessibilityLabel)
    }
}
