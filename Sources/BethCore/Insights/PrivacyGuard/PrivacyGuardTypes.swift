import Foundation

public enum PIIEntityKind: String, CaseIterable, Sendable {
    case emailAddress = "EMAIL_ADDRESS"
    case phoneNumber = "PHONE_NUMBER"
    case creditCard = "CREDIT_CARD"
    case iban = "IBAN"
    case usSocialSecurityNumber = "US_SSN"
    case ipAddress = "IP_ADDRESS"
    case person = "PERSON"
    case location = "LOCATION"
    case denyTerm = "DENY"

    var priority: Int {
        switch self {
        case .denyTerm: 0
        case .emailAddress: 1
        case .iban: 2
        case .creditCard: 3
        case .usSocialSecurityNumber: 4
        case .ipAddress: 5
        case .phoneNumber: 6
        case .person: 7
        case .location: 8
        }
    }
}

struct PIIMatch: Equatable {
    var range: Range<String.Index>
    var kind: PIIEntityKind
    var canonicalValue: String
}

public struct PrivacyGuardConfiguration: Equatable, Sendable {
    public static let standard = PrivacyGuardConfiguration()

    public var redactsPersonalData: Bool
    public var redactsNames: Bool
    public var denyTerms: [String]
    public var allowTerms: [String]

    public init(redactsPersonalData: Bool = true, redactsNames: Bool = true, denyTerms: [String] = [], allowTerms: [String] = []) {
        self.redactsPersonalData = redactsPersonalData
        self.redactsNames = redactsNames
        self.denyTerms = denyTerms
        self.allowTerms = allowTerms
    }
}
