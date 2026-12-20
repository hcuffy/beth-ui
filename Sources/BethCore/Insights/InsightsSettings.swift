import Foundation
import Observation

@MainActor
@Observable
public final class InsightsSettings {
    private static let enabledKey = "insightsEnabled"
    private static let skillsKey = "insightsScansSkills"
    private static let sessionsKey = "insightsScansSessions"
    private static let gitKey = "insightsScansGit"
    private static let appsKey = "insightsScansApps"
    private static let scheduleKey = "insightsSchedule"
    private static let rootsKey = "insightsRoots"
    private static let lastScanKey = "insightsLastScanDate"
    private static let personalDataKey = "insightsPIIRedactionEnabled"
    private static let namesKey = "insightsNameRedactionEnabled"
    private static let denyTermsKey = "insightsPrivacyDenyTerms"
    private static let allowTermsKey = "insightsPrivacyAllowTerms"

    static let maximumTermLength = 80
    static let maximumTermCount = 200

    @ObservationIgnored private let userDefaults: UserDefaults

    public var isEnabled: Bool {
        didSet { userDefaults.set(isEnabled, forKey: Self.enabledKey) }
    }

    public var scansSkills: Bool {
        didSet { userDefaults.set(scansSkills, forKey: Self.skillsKey) }
    }

    public var scansSessions: Bool {
        didSet { userDefaults.set(scansSessions, forKey: Self.sessionsKey) }
    }

    public var scansGit: Bool {
        didSet { userDefaults.set(scansGit, forKey: Self.gitKey) }
    }

    public var scansApps: Bool {
        didSet { userDefaults.set(scansApps, forKey: Self.appsKey) }
    }

    public var schedule: InsightSchedule {
        didSet { userDefaults.set(schedule.rawValue, forKey: Self.scheduleKey) }
    }

    public var redactsPersonalData: Bool {
        didSet { userDefaults.set(redactsPersonalData, forKey: Self.personalDataKey) }
    }

    public var redactsNames: Bool {
        didSet { userDefaults.set(redactsNames, forKey: Self.namesKey) }
    }

    public private(set) var denyTerms: [String]
    public private(set) var allowTerms: [String]
    public private(set) var roots: [String]

    public var lastScanDate: Date? {
        didSet { userDefaults.set(lastScanDate, forKey: Self.lastScanKey) }
    }

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        isEnabled = userDefaults.bool(forKey: Self.enabledKey)
        scansSkills = userDefaults.object(forKey: Self.skillsKey) as? Bool ?? true
        scansSessions = userDefaults.object(forKey: Self.sessionsKey) as? Bool ?? true
        scansGit = userDefaults.object(forKey: Self.gitKey) as? Bool ?? true
        scansApps = userDefaults.object(forKey: Self.appsKey) as? Bool ?? true
        schedule = userDefaults.string(forKey: Self.scheduleKey).flatMap(InsightSchedule.init(rawValue:)) ?? .manualOnly
        roots = userDefaults.stringArray(forKey: Self.rootsKey) ?? []
        redactsPersonalData = userDefaults.object(forKey: Self.personalDataKey) as? Bool ?? true
        redactsNames = userDefaults.object(forKey: Self.namesKey) as? Bool ?? true
        denyTerms = userDefaults.stringArray(forKey: Self.denyTermsKey) ?? []
        allowTerms = userDefaults.stringArray(forKey: Self.allowTermsKey) ?? []
        lastScanDate = userDefaults.object(forKey: Self.lastScanKey) as? Date
    }

    @discardableResult
    public func addRoot(_ path: String) -> Bool {
        let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
        guard !standardized.isEmpty, standardized != "/", !roots.contains(standardized), !InsightPathPolicy.isProtected(path: standardized) else {
            return false
        }
        roots.append(standardized)
        userDefaults.set(roots, forKey: Self.rootsKey)
        return true
    }

    public func removeRoot(_ path: String) {
        roots.removeAll { $0 == path }
        userDefaults.set(roots, forKey: Self.rootsKey)
    }

    public var privacyConfiguration: PrivacyGuardConfiguration {
        PrivacyGuardConfiguration(redactsPersonalData: redactsPersonalData, redactsNames: redactsNames, denyTerms: denyTerms, allowTerms: allowTerms)
    }

    @discardableResult
    public func addDenyTerm(_ term: String) -> Bool {
        guard let added = Self.adding(term, to: denyTerms) else { return false }
        denyTerms = added
        userDefaults.set(denyTerms, forKey: Self.denyTermsKey)
        return true
    }

    public func removeDenyTerm(_ term: String) {
        denyTerms.removeAll { $0 == term }
        userDefaults.set(denyTerms, forKey: Self.denyTermsKey)
    }

    @discardableResult
    public func addAllowTerm(_ term: String) -> Bool {
        guard let added = Self.adding(term, to: allowTerms) else { return false }
        allowTerms = added
        userDefaults.set(allowTerms, forKey: Self.allowTermsKey)
        return true
    }

    public func removeAllowTerm(_ term: String) {
        allowTerms.removeAll { $0 == term }
        userDefaults.set(allowTerms, forKey: Self.allowTermsKey)
    }

    private static func adding(_ term: String, to terms: [String]) -> [String]? {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maximumTermLength, terms.count < maximumTermCount else { return nil }
        guard !terms.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) else { return nil }
        return terms + [trimmed]
    }

    public func isDue(now: Date) -> Bool {
        guard isEnabled, let interval = schedule.interval else { return false }
        guard let lastScanDate else { return true }
        return now.timeIntervalSince(lastScanDate) >= interval
    }

    public var scanRequest: InsightScanRequest {
        InsightScanRequest(
            roots: roots,
            sources: InsightSourceSelection(skills: scansSkills, sessions: scansSessions, git: scansGit, apps: scansApps))
    }
}
