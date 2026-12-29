import Foundation

extension AppSettings {
    public static func storedBaseUrlProblem(_ text: String) -> String? {
        baseUrlReason(text).map { "This saved address is not secure, so Beth does not use it. \($0)" }
    }

    private static func baseUrlReason(_ text: String) -> String? {
        do {
            _ = try TaskHttpStatus.validatedBaseUrl(text)
            return nil
        } catch {
            return "\(error.message) It must start with https://."
        }
    }

    public func saveBaseUrl(_ text: String, for source: TaskSource) -> String? {
        if let reason = Self.baseUrlReason(text) { return "Not saved. \(reason)" }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch source {
        case .github: githubBaseUrl = trimmed
        case .gitlab: gitlabBaseUrl = trimmed
        case .linear: break
        }
        return nil
    }
}
