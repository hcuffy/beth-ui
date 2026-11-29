import BethCore
import SwiftUI

extension AgentStatus {
    var color: Color {
        switch self {
        case .working: .blue
        case .waitingForReply: .orange
        case .needsPermission: .red
        case .doneUnseen: .green
        case .idle: .gray
        }
    }
}
