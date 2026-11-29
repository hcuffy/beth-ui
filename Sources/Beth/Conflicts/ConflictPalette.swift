import AppKit
import BethCore
import SwiftUI

@MainActor
enum ConflictMetrics {
    static let fontSize: CGFloat = 12
    static let gutterWidth: CGFloat = 36
    static let proposalHeaderHeight: CGFloat = 46
    static let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
    static let lineHeight: CGFloat = ceil(NSLayoutManager().defaultLineHeight(for: font))
}

struct ConflictMarkerStyle {
    let color: Color
    let symbol: String
}

enum ConflictPalette {
    static let aiColor = Color.purple

    static func sideStyle(chunk: MergeChunk, side: MergeSide) -> ConflictMarkerStyle? {
        switch chunk.kind {
        case .unchanged: nil
        case .conflict: ConflictMarkerStyle(color: .red, symbol: "!")
        case .bothSame: ConflictMarkerStyle(color: .blue, symbol: "=")
        case .oursOnly: side == .ours ? changeStyle(base: chunk.base, side: chunk.ours) : nil
        case .theirsOnly: side == .theirs ? changeStyle(base: chunk.base, side: chunk.theirs) : nil
        }
    }

    static func resultStyle(chunk: MergeChunk, isResolved: Bool, hasProposal: Bool) -> ConflictMarkerStyle? {
        if hasProposal {
            return ConflictMarkerStyle(color: aiColor, symbol: "AI")
        }
        if chunk.kind == .conflict, !isResolved {
            return ConflictMarkerStyle(color: .red, symbol: "!")
        }
        if chunk.kind != .unchanged, !isResolved {
            return ConflictMarkerStyle(color: .gray, symbol: "·")
        }
        return nil
    }

    private static func changeStyle(base: [String], side: [String]) -> ConflictMarkerStyle {
        if base.isEmpty {
            return ConflictMarkerStyle(color: .green, symbol: "+")
        }
        if side.isEmpty {
            return ConflictMarkerStyle(color: .gray, symbol: "−")
        }
        return ConflictMarkerStyle(color: .blue, symbol: "~")
    }
}
