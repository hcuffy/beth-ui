import Testing

@testable import BethCore

struct InsightPIIRedactorTests {
    private func redact(_ text: String, names: Bool = false, deny: [String] = [], allow: [String] = []) -> String {
        let configuration = PrivacyGuardConfiguration(redactsNames: names, denyTerms: deny, allowTerms: allow)
        return InsightPIIRedactor(configuration: configuration).redact(text, session: InsightRedactionSession())
    }

    @Test func emailAddressesBecomePlaceholders() {
        #expect(redact("mail alice@example.com now") == "mail <EMAIL_ADDRESS_1> now")
        #expect(redact("cc: bob.smith+tag@mail.example.co.uk.") == "cc: <EMAIL_ADDRESS_1>.")
        #expect(redact("see icon@2x.png and @scope/package") == "see icon@2x.png and @scope/package")
    }

    @Test func phoneNumbersBecomePlaceholders() {
        #expect(redact("call +49 89 123456 today") == "call <PHONE_NUMBER_1> today")
        #expect(redact("call +1 (212) 555-0142 today") == "call <PHONE_NUMBER_1> today")
        #expect(redact("call (212) 555-0142") == "call <PHONE_NUMBER_1>")
        #expect(redact("call 212-555-0142.") == "call <PHONE_NUMBER_1>.")
        #expect(redact("call 212.555.0142") == "call <PHONE_NUMBER_1>")
    }

    @Test func numbersThatAreNotPhonesStayVisible() {
        let texts = [
            "2024-01-15 10:30:45", "2024-01-15T10:30:45Z", "version 1.2.3", "v10.15.7", "port 8080", "localhost:3000/api",
            "Sources/File.swift:123:45",
            "1700000000000", "build 20240115", "123-45", "+12", "line 1234567", "0123-456-7890", "3.14159265",
        ]
        for text in texts {
            #expect(redact(text) == text)
        }
    }

    @Test func validCardNumbersBecomePlaceholders() {
        #expect(redact("pay 4111 1111 1111 1111 now") == "pay <CREDIT_CARD_1> now")
        #expect(redact("pay 5555-5555-5555-4444.") == "pay <CREDIT_CARD_1>.")
        #expect(redact("amex 378282246310005") == "amex <CREDIT_CARD_1>")
        #expect(redact("id 1234 4111111111111111") == "id 1234 <CREDIT_CARD_1>")
    }

    @Test func invalidCardNumbersStayVisible() {
        #expect(redact("pay 4111 1111 1111 1112") == "pay 4111 1111 1111 1112")
        #expect(redact("epoch 1700000000008") == "epoch 1700000000008")
        #expect(redact("long 41111111111111111111") == "long 41111111111111111111")
    }

    @Test func validIbansBecomePlaceholders() {
        #expect(redact("account DE89 3704 0044 0532 0130 00 ok") == "account <IBAN_1> ok")
        #expect(redact("account GB82WEST12345698765432.") == "account <IBAN_1>.")
        #expect(redact("NL91 ABNA 0417 1643 00") == "<IBAN_1>")
    }

    @Test func invalidIbansStayVisible() {
        #expect(redact("DE89 3704 0044 0532 0130 01") == "DE89 3704 0044 0532 0130 01")
        #expect(redact("XX89 3704 0044 0532 0130 00") == "XX89 3704 0044 0532 0130 00")
    }

    @Test func socialSecurityNumbersBecomePlaceholders() {
        #expect(redact("ssn 123-45-6789 on file") == "ssn <US_SSN_1> on file")
        #expect(
            redact("ssn 000-12-3456 666-12-3456 987-65-4321 123-00-4567 123-45-0000")
                == "ssn 000-12-3456 666-12-3456 987-65-4321 123-00-4567 123-45-0000")
        #expect(redact("serial 1123-45-67890") == "serial 1123-45-67890")
    }

    @Test func ipAddressesBecomePlaceholders() {
        #expect(redact("host 203.0.113.42:8080 down") == "host <IP_ADDRESS_1>:8080 down")
        #expect(redact("from 198.51.100.7.") == "from <IP_ADDRESS_1>.")
        #expect(redact("ssh 10.0.0.12") == "ssh <IP_ADDRESS_1>")
        #expect(redact("v6 2001:db8::1 up") == "v6 <IP_ADDRESS_1> up")
        #expect(redact("[2001:db8:85a3::8a2e:370:7334]:443") == "[<IP_ADDRESS_1>]:443")
        #expect(redact("link fe80::1") == "link <IP_ADDRESS_1>")
    }

    @Test func versionsAndLoopbackAreNotIpAddresses() {
        let texts = [
            "version 1.2.3.4", "v1.2.3.4", "Swift 6.2.0.1", "1.2.3.4.5", "build=10.0.19045.1", "1.02.3.4", "300.1.1.1", "127.0.0.1", "0.0.0.0", "::1",
            "std::vector", "Add::bad", "12:30:45", "aa:bb:cc:dd:ee:ff",
        ]
        for text in texts {
            #expect(redact(text) == text)
        }
    }

    @Test func sameValueKeepsTheSamePlaceholderInOneSession() {
        let session = InsightRedactionSession()
        let redactor = InsightPIIRedactor(configuration: PrivacyGuardConfiguration(redactsNames: false))
        #expect(
            redactor.redact("alice@example.com wrote to bob@example.com and ALICE@example.com", session: session)
                == "<EMAIL_ADDRESS_1> wrote to <EMAIL_ADDRESS_2> and <EMAIL_ADDRESS_1>")
        #expect(redactor.redact("again bob@example.com and carol@example.com", session: session) == "again <EMAIL_ADDRESS_2> and <EMAIL_ADDRESS_3>")
    }

    @Test func numberingRestartsPerSessionAndPerKind() {
        let text = "alice@example.com from 203.0.113.42 and 203.0.113.43 via 203.0.113.42"
        #expect(redact(text) == "<EMAIL_ADDRESS_1> from <IP_ADDRESS_1> and <IP_ADDRESS_2> via <IP_ADDRESS_1>")
        #expect(redact(text) == redact(text))
    }

    @Test func existingPlaceholdersAreKeptAndNeverReused() {
        let session = InsightRedactionSession()
        let redactor = InsightPIIRedactor(configuration: PrivacyGuardConfiguration(redactsNames: false))
        #expect(redactor.redact("<EMAIL_ADDRESS_1> and alice@example.com", session: session) == "<EMAIL_ADDRESS_1> and <EMAIL_ADDRESS_2>")
        #expect(redactor.redact("<EMAIL_ADDRESS_2>", session: InsightRedactionSession()) == "<EMAIL_ADDRESS_2>")
    }

    @Test func personalDataSwitchTurnsDetectionOff() {
        let configuration = PrivacyGuardConfiguration(redactsPersonalData: false, redactsNames: false)
        let text = "alice@example.com 4111 1111 1111 1111 203.0.113.42"
        #expect(InsightPIIRedactor(configuration: configuration).redact(text, session: InsightRedactionSession()) == text)
    }

    @Test func overlappingEntitiesResolveByPriority() {
        #expect(redact("card 4111 1111 1111 1111 and mail a1111111111111111@example.com") == "card <CREDIT_CARD_1> and mail <EMAIL_ADDRESS_1>")
        #expect(redact("DE89370400440532013000") == "<IBAN_1>")
    }
}
