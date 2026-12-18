import Foundation

extension TMetricStore {
    static func result(for timer: TMetricTimer?) -> CustomTestResult {
        guard let timer else { return CustomTestResult(isSuccess: true, summary: "No timer running.") }
        let project = timer.projectName.map { " (\($0))" } ?? ""
        let elapsed = timer.elapsedText().map { ", running \($0)" } ?? ""
        return CustomTestResult(isSuccess: true, summary: "Timer running: \(timer.taskName)\(project)\(elapsed)")
    }

    static func stateText(_ state: TMetricConnectionState) -> String {
        switch state {
        case .notLinked: "TMetric is not linked"
        case .serverMissing: "the linked TMetric server was not found"
        case .needsConfirmation: "the TMetric server needs confirmation"
        case .failed(let message): ControlCharacterSanitizer.singleLine(message)
        case .idle, .connecting, .connected: "TMetric did not answer"
        }
    }

    static func message(for error: any Error) -> String {
        if let known = error as? McpTestError { return known.message }
        if let known = error as? TMetricError { return known.message }
        return error.localizedDescription
    }
}
