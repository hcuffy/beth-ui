import Testing

@testable import BethCore

struct AgentStatusOrderingTests {
    @Test func attentionStatusesSortFirst() {
        let sorted = AgentStatus.allCases.sorted { $0.attentionRank < $1.attentionRank }
        #expect(sorted.first == .needsPermission)
        #expect(sorted[1] == .waitingForReply)
        #expect(sorted.last == .idle)
    }

    @Test func attentionRanksAreUnique() {
        let ranks = Set(AgentStatus.allCases.map(\.attentionRank))
        #expect(ranks.count == AgentStatus.allCases.count)
    }

    @Test func symbolsAreDistinct() {
        let symbols = Set(AgentStatus.allCases.map(\.symbolName))
        #expect(symbols.count == AgentStatus.allCases.count)
    }

    @Test func onlyBlockingStatusesNeedAttention() {
        let attention = AgentStatus.allCases.filter(\.needsAttention)
        #expect(Set(attention) == [.needsPermission, .waitingForReply])
    }

    @Test func accessibilityLabelsAreNotEmpty() {
        for status in AgentStatus.allCases {
            #expect(!status.accessibilityLabel.isEmpty)
        }
    }
}
