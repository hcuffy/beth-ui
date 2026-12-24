import Foundation

public struct LaunchEnvironment: Sendable {
    public var appVersion: String
    public var isOnlyCopy: Bool
    public var legacyMarkerPath: String

    public init(appVersion: String, isOnlyCopy: Bool, legacyMarkerPath: String = BethSupportPaths().runMarker) {
        self.appVersion = appVersion
        self.isOnlyCopy = isOnlyCopy
        self.legacyMarkerPath = legacyMarkerPath
    }
}

public struct LaunchSession: Sendable {
    public static let stabilityDelay: Duration = .seconds(45)
    public static let untracked = LaunchSession(journal: nil, appVersion: "")

    private let journal: LaunchJournal?
    private let appVersion: String

    private init(journal: LaunchJournal?, appVersion: String) {
        self.journal = journal
        self.appVersion = appVersion
    }

    public static func begin(journal: LaunchJournal, environment: LaunchEnvironment) -> (session: LaunchSession, decision: LaunchDecision) {
        if environment.isOnlyCopy {
            try? journal.migrateRunMarker(path: environment.legacyMarkerPath, appVersion: environment.appVersion)
        }
        let records = (try? journal.load()) ?? []
        let isOwnedElsewhere = !environment.isOnlyCopy && records.last.map { $0.phase != .exitedCleanly } == true
        guard !isOwnedElsewhere else { return (.untracked, LaunchVerdict.decide(records: [], crashes: [])) }
        try? journal.beginLaunch(appVersion: environment.appVersion)
        let session = LaunchSession(journal: journal, appVersion: environment.appVersion)
        return (session, LaunchVerdict.decide(records: records, crashes: []))
    }

    public func enter(_ feature: FeatureId) {
        try? journal?.enter(feature)
    }

    public func leave() {
        try? journal?.leave()
    }

    public func markStable() {
        try? journal?.markStable()
    }

    public func markCleanExit() {
        try? journal?.markCleanExit()
    }

    public func reopen() {
        try? journal?.beginLaunch(appVersion: appVersion)
        markStable()
    }
}
