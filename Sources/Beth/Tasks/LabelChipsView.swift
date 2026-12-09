import BethCore
import SwiftUI

struct LabelChipsView: View {
    let chips: [LabelChip]
    var limit = Int.max

    var body: some View {
        HStack(spacing: 4) {
            ForEach(chips.prefix(limit)) { chip in
                LabelChipView(chip: chip)
            }
            if chips.count > limit {
                Text("+\(chips.count - limit)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .tooltip(chips.dropFirst(limit).map(\.text).joined(separator: ", "))
            }
        }
    }
}

private struct LabelChipView: View {
    let chip: LabelChip

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text(verbatim: chip.text)
                .lineLimit(1)
        }
        .font(.caption2.weight(.medium))
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .background(color.opacity(0.18), in: .capsule)
    }

    private var color: Color {
        if let named = chip.color { return named.swiftUIColor }
        guard let hex = chip.sourceHex, let value = Int(hex, radix: 16) else { return .gray }
        return Color(
            red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
}

extension LabelColor {
    var swiftUIColor: Color {
        switch self {
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .blue: .blue
        case .purple: .purple
        case .gray: .gray
        }
    }
}
