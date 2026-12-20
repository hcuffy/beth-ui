import Testing

@testable import BethCore

struct PIIChecksumTests {
    @Test func validCardNumbersPassLuhn() {
        for number in ["4111111111111111", "5555555555554444", "378282246310005", "6011111111111117", "4222222222222"] {
            #expect(PIIChecksums.isValidLuhn(number))
        }
    }

    @Test func invalidCardNumbersFailLuhn() {
        for number in ["4111111111111112", "5555555555554445", "378282246310006", "1234567890123456", "abcd", ""] {
            #expect(!PIIChecksums.isValidLuhn(number))
        }
    }

    @Test func plausibleCardsNeedKnownIssuerAndLength() {
        #expect(PIICardDetector.isPlausibleCardNumber("4111111111111111"))
        #expect(PIICardDetector.isPlausibleCardNumber("378282246310005"))
        #expect(!PIICardDetector.isPlausibleCardNumber("1700000000008"))
        #expect(!PIICardDetector.isPlausibleCardNumber("41111111111111111"))
    }

    @Test func validIbansPassModuloNinetySeven() {
        for iban in ["DE89 3704 0044 0532 0130 00", "GB82WEST12345698765432", "FR14 2004 1010 0505 0001 3M02 606", "NL91 ABNA 0417 1643 00"] {
            #expect(PIIChecksums.isValidIBAN(iban))
        }
    }

    @Test func invalidIbansAreRejected() {
        #expect(!PIIChecksums.isValidIBAN("DE89 3704 0044 0532 0130 01"))
        #expect(!PIIChecksums.isValidIBAN("GB82WEST1234569876543"))
        #expect(!PIIChecksums.isValidIBAN("ZZ89370400440532013000"))
        #expect(!PIIChecksums.isValidIBAN("DE89"))
        #expect(!PIIChecksums.isValidIBAN("DE89 3704 0044 0532 0130 0!"))
    }
}
