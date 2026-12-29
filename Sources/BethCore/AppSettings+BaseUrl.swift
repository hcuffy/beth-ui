import Foundation

extension AppSettings {
    public static func baseUrlProblem(_ text: String) -> String? {
        do {
            _ = try TaskHttpStatus.validatedBaseUrl(text)
            return nil
        } catch {
            return "Not saved. \(error.message) It must start with https://."
        }
    }

    public func saveBaseUrl(_ text: String, for source: TaskSource) -> String? {
        if let problem = Self.baseUrlProblem(text) { return problem }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch source {
        case .github: githubBaseUrl = trimmed
        case .gitlab: gitlabBaseUrl = trimmed
        case .linear: break
        }
        return nil
    }
}
