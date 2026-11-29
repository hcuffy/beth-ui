import Foundation

public struct AIProposal: Sendable, Equatable {
    public let chunkIndex: Int
    public let text: String
    public let explanation: String

    public init(chunkIndex: Int, text: String, explanation: String) {
        self.chunkIndex = chunkIndex
        self.text = text
        self.explanation = explanation
    }

    public var lines: [String] {
        TextLines.lines(fromEditedText: text)
    }
}
