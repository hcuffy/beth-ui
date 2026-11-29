import Testing

@testable import BethCore

struct TimeoutFlagRaceTests {
    @Test func aFinishedOperationCannotExpireLater() {
        let flag = TimeoutFlag()
        flag.finish()
        #expect(!flag.expire())
        #expect(!flag.isSet)
    }

    @Test func anExpiredOperationStaysExpiredWhenItFinishes() {
        let flag = TimeoutFlag()
        #expect(flag.expire())
        flag.finish()
        #expect(flag.isSet)
    }

    @Test func onlyTheFirstExpiryWins() {
        let flag = TimeoutFlag()
        #expect(flag.expire())
        #expect(!flag.expire())
        #expect(flag.isSet)
    }
}
