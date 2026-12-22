import BethCore
import Foundation

struct LaunchRequest {
    var environment: LaunchEnvironment?
    var isSafeModeRequested: Bool
    var didResetFail: Bool
}

@MainActor
enum AppLaunch {
    private(set) static var session = LaunchSession.untracked
    private(set) static var sequence = makeSequence(decision: undecided, request: LaunchRequest(isSafeModeRequested: false, didResetFail: false))
    private(set) static var supervisor = makeSupervisor(sequence: sequence)

    private static var undecided: LaunchDecision { LaunchVerdict.decide(records: [], crashes: []) }

    static func begin(_ request: LaunchRequest) {
        var decision = undecided
        if let environment = request.environment {
            (session, decision) = LaunchSession.begin(journal: LaunchJournal(), environment: environment)
        }
        sequence = makeSequence(decision: decision, request: request)
        supervisor = makeSupervisor(sequence: sequence)
    }

    private static func makeSupervisor(sequence: StartupSequence) -> FeatureSupervisor {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        return FeatureSupervisor(startup: sequence, environment: SupervisorEnvironment(appVersion: version))
    }

    private static func makeSequence(decision: LaunchDecision, request: LaunchRequest) -> StartupSequence {
        let context = LaunchContext(decision: decision, isSafeModeRequested: request.isSafeModeRequested, didResetFail: request.didResetFail)
        return StartupSequence(context: context, session: session)
    }
}
