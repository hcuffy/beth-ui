import Foundation

public enum RedirectPolicy {
    public static func allows(from original: URL, to target: URL) -> Bool {
        guard let originalHost = CustomAccountValidator.normalizedHost(of: original),
            let targetHost = CustomAccountValidator.normalizedHost(of: target),
            originalHost == targetHost, allowsPortChange(from: original, to: target)
        else { return false }
        let originalScheme = original.scheme?.lowercased()
        let targetScheme = target.scheme?.lowercased()
        if originalScheme == "https" { return targetScheme == "https" }
        return targetScheme == "http" || targetScheme == "https"
    }
}

extension RedirectPolicy {
    fileprivate static func allowsPortChange(from original: URL, to target: URL) -> Bool {
        if effectivePort(of: original) == effectivePort(of: target) { return true }
        return original.scheme?.lowercased() == "http" && target.scheme?.lowercased() == "https" && original.port == nil && target.port == nil
    }

    fileprivate static func effectivePort(of url: URL) -> Int? {
        if let port = url.port { return port }
        switch url.scheme?.lowercased() {
        case "https": return 443
        case "http": return 80
        default: return nil
        }
    }
}

final class SameHostRedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
    ) async -> URLRequest? {
        guard let original = task.originalRequest?.url, let target = request.url, RedirectPolicy.allows(from: original, to: target) else {
            return nil
        }
        return request
    }
}

public enum HardenedSession {
    public static let requestTimeout: TimeInterval = 10

    public static func configuration(timeout: TimeInterval = requestTimeout) -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        configuration.waitsForConnectivity = false
        return configuration
    }

    static func make(configuration: URLSessionConfiguration) -> URLSession {
        URLSession(configuration: configuration, delegate: SameHostRedirectDelegate(), delegateQueue: nil)
    }
}
