import Foundation

public struct BaseUrlCommit: Equatable, Sendable {
    public var problem: String?
    public var needsRefresh: Bool
}

extension AppSettings {
    public static func storedBaseUrlProblem(_ text: String) -> String? {
        let isPlainHttp = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines))?.scheme?.lowercased() == "http"
        let fault = isPlainHttp ? "not secure" : "not valid"
        return baseUrlReason(text).map { "This saved address is \(fault), so Beth does not use it. \($0)" }
    }

    public func commitBaseUrl(_ draft: String, for source: TaskSource) -> BaseUrlCommit {
        let stored = baseUrl(for: source)
        if draft == stored { return BaseUrlCommit(problem: Self.storedBaseUrlProblem(stored), needsRefresh: false) }
        let problem = saveBaseUrl(draft, for: source)
        return BaseUrlCommit(problem: problem, needsRefresh: problem == nil && baseUrl(for: source) != stored)
    }

    public func baseUrl(for source: TaskSource) -> String {
        switch source {
        case .github: githubBaseUrl
        case .gitlab: gitlabBaseUrl
        case .linear: ""
        }
    }

    private static func baseUrlReason(_ text: String) -> String? {
        do {
            _ = try TaskHttpStatus.validatedBaseUrl(text)
            return nil
        } catch {
            let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines))
            guard url?.user == nil, url?.password == nil else { return "The address must not contain a user name or password." }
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
