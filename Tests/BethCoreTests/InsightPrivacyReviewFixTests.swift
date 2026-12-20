import Foundation
import Testing

@testable import BethCore

struct InsightPrivacyReviewFixTests {
    private func redact(_ text: String, configuration: PrivacyGuardConfiguration = PrivacyGuardConfiguration(redactsNames: false)) -> String {
        InsightPIIRedactor(configuration: configuration).redact(text, session: InsightRedactionSession())
    }

    @Test func denyTermInsideAnEmailMasksTheWholeAddress() {
        let configuration = PrivacyGuardConfiguration(redactsNames: false, denyTerms: ["example"])
        #expect(redact("mail john.doe@example.com now", configuration: configuration) == "mail <EMAIL_ADDRESS_1> now")
        #expect(redact("example mail john.doe@example.com", configuration: configuration) == "<DENY_1> mail <EMAIL_ADDRESS_1>")
    }

    @Test func denyTermInsideANameMasksTheWholeName() {
        let configuration = PrivacyGuardConfiguration(denyTerms: ["Smith"])
        #expect(redact("Ask John Smith now", configuration: configuration) == "Ask <PERSON_1> now")
        #expect(!redact("Ask Smith Corp now", configuration: configuration).contains("Smith"))
    }

    @Test func denyTermInsideOtherEntitiesMasksTheWholeEntity() {
        let configuration = PrivacyGuardConfiguration(redactsNames: false, denyTerms: ["113.42"])
        #expect(redact("ip 203.0.113.42 up", configuration: configuration) == "ip <IP_ADDRESS_1> up")
    }

    @Test func partiallyOverlappingDenyTermExtendsTheMask() {
        let configuration = PrivacyGuardConfiguration(redactsNames: false, denyTerms: ["mail alice"])
        #expect(redact("send alice@example.com now", configuration: configuration) == "send <EMAIL_ADDRESS_1> now")
        #expect(redact("a mail alice@example.com b", configuration: configuration) == "a <EMAIL_ADDRESS_1> b")
    }

    @Test func hugeReservedNumbersDoNotTrap() {
        let configuration = PrivacyGuardConfiguration()
        let session = InsightRedactionSession()
        let redactor = InsightPIIRedactor(configuration: configuration)
        let result = redactor.redact("<PERSON_9223372036854775807> and Bob Smith", session: session)
        #expect(result == "<PERSON_9223372036854775807> and <PERSON_1>")
        #expect(
            redactor.redact("<EMAIL_ADDRESS_99999999999999999999> a@example.com", session: session)
                == "<EMAIL_ADDRESS_99999999999999999999> <EMAIL_ADDRESS_1>")
    }

    @Test func reservedNumbersAreCappedAtTheLimit() {
        let redactor = InsightPIIRedactor(configuration: PrivacyGuardConfiguration(redactsNames: false))
        let atLimit = "<EMAIL_ADDRESS_\(InsightRedactionSession.maximumReservedNumber)> a@example.com"
        #expect(
            redactor.redact(atLimit, session: InsightRedactionSession()).hasSuffix(
                "<EMAIL_ADDRESS_\(InsightRedactionSession.maximumReservedNumber + 1)>"))
        let overLimit = "<EMAIL_ADDRESS_\(InsightRedactionSession.maximumReservedNumber + 1)> a@example.com"
        #expect(redactor.redact(overLimit, session: InsightRedactionSession()).hasSuffix("<EMAIL_ADDRESS_1>"))
    }

    @Test func insightTitleAndExamplesShareOneSession() {
        let input = InsightAnalysisInput(now: Date(timeIntervalSince1970: 1_000_000), skills: nil, sessions: nil)
        let draft = InsightDraft(
            kind: .createSkill, key: "prompt: alice@example.com", title: "Mail alice@example.com", count: 3, windowDays: 30,
            examples: ["alice@example.com wrote", "bob@example.com wrote", "alice@example.com again"])
        let insight = input.insight(from: draft)
        #expect(insight.title == "Mail <EMAIL_ADDRESS_1>")
        #expect(insight.evidence.examples == ["<EMAIL_ADDRESS_1> wrote", "<EMAIL_ADDRESS_2> wrote", "<EMAIL_ADDRESS_1> again"])
        #expect(insight.signalKey == "prompt: <EMAIL_ADDRESS_1>")
    }

    @Test func addressesAfterHostWordsAreMasked() {
        #expect(redact("ssh node 10.0.0.12") == "ssh node <IP_ADDRESS_1>")
        #expect(redact("API: 192.168.1.20") == "API: <IP_ADDRESS_1>")
        #expect(redact("tag 10.0.0.1") == "tag <IP_ADDRESS_1>")
        #expect(redact("go 10.0.0.1") == "go <IP_ADDRESS_1>")
        #expect(redact("ssh v 10.0.0.1") == "ssh v <IP_ADDRESS_1>")
    }

    @Test func versionWordsStillKeepVersions() {
        for text in ["version 1.2.3.4", "Version: 1.2.3.4", "v1.2.3.4", "build 10.0.19045.1", "release=1.2.3.4", "macOS 15.1.2.3"] {
            #expect(redact(text) == text)
        }
    }

    @Test func lowercaseIbansAreMasked() {
        #expect(redact("account de89 3704 0044 0532 0130 00 ok") == "account <IBAN_1> ok")
        #expect(redact("DE89 3704 0044 0532 0130 00 and de89370400440532013000") == "<IBAN_1> and <IBAN_1>")
        #expect(redact("de89 3704 0044 0532 0130 01") == "de89 3704 0044 0532 0130 01")
        #expect(redact("code12 and abcd1234") == "code12 and abcd1234")
    }

    @Test func surnamePrefixesAreNotTreatedAsCode() {
        let configuration = PrivacyGuardConfiguration()
        #expect(redact("Ask Ryan McDonald about it", configuration: configuration) == "Ask <PERSON_1> about it")
        #expect(redact("Ask Maria DeAngelo about it", configuration: configuration) == "Ask <PERSON_1> about it")
    }

    @Test func nameParticlesAreKept() {
        #expect(redact("Ask Jan de Vries about it", configuration: PrivacyGuardConfiguration()) == "Ask <PERSON_1> about it")
    }

    @Test func middleInitialsJoinTheName() {
        let configuration = PrivacyGuardConfiguration()
        #expect(redact("Ask John F. Smith about it", configuration: configuration) == "Ask <PERSON_1> about it")
        #expect(redact("Ask Anna K. L. Meyer about it", configuration: configuration) == "Ask <PERSON_1> about it")
    }

    @Test func codeCamelCaseIsStillNotAName() {
        let configuration = PrivacyGuardConfiguration()
        for text in ["Open MyViewController now", "Call BerlinOffice now", "Use DeFactoHandler now", "Run ParisView.swift"] {
            #expect(redact(text, configuration: configuration) == text)
        }
    }

    @Test func particleSurnamesAreMaskedWithAndWithoutAFirstName() {
        let configuration = PrivacyGuardConfiguration()
        #expect(redact("Ask Pieter van der Berg about it", configuration: configuration) == "Ask <PERSON_1> about it")
        #expect(redact("met van der Berg today", configuration: configuration) == "met <PERSON_1> today")
    }

    @Test func overlappingDenyTermsMergeIntoOneMask() {
        let configuration = PrivacyGuardConfiguration(redactsNames: false, denyTerms: ["foo bar", "bar baz"])
        #expect(redact("x foo bar baz y", configuration: configuration) == "x <DENY_1> y")
        #expect(redact("foo bar and bar baz and foo bar baz", configuration: configuration) == "<DENY_1> and <DENY_2> and <DENY_3>")
    }
}
