import Foundation
import Synchronization

public protocol UpdateNetwork: Sendable {
    func fetch(_ url: URL) async throws(UpdateError) -> Data
    func download(_ url: URL, to destination: URL, progress: @escaping @Sendable (Double) -> Void) async throws(UpdateError)
}

public enum UpdateHostPolicy {
    public static let hosts: Set<String> = [
        "api.github.com", "github.com", "objects.githubusercontent.com", "release-assets.githubusercontent.com",
        "github-releases.githubusercontent.com",
    ]

    public static func allows(_ url: URL) -> Bool {
        guard url.scheme == "https", url.user == nil, url.password == nil, let host = url.host?.lowercased() else { return false }
        return hosts.contains(host) && (url.port == nil || url.port == 443)
    }
}

public struct HardenedUpdateNetwork: UpdateNetwork {
    public static let maximumListBytes = 2_000_000
    public static let maximumDownloadBytes = 300_000_000

    private let session: URLSession
    private let userAgent: String

    public init(userAgent: String) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 1800
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
        self.userAgent = userAgent
    }

    public func fetch(_ url: URL) async throws(UpdateError) -> Data {
        guard UpdateHostPolicy.allows(url) else { throw .network("The address is not allowed.") }
        do {
            let (data, response) = try await session.data(for: request(for: url), delegate: UpdateTransferDelegate(onProgress: { _ in }))
            try Self.check(response)
            guard data.count <= Self.maximumListBytes else { throw UpdateError.tooLarge }
            return data
        } catch let error as UpdateError {
            throw error
        } catch {
            throw .network(error.localizedDescription)
        }
    }

    public func download(_ url: URL, to destination: URL, progress: @escaping @Sendable (Double) -> Void) async throws(UpdateError) {
        guard UpdateHostPolicy.allows(url) else { throw .network("The address is not allowed.") }
        let delegate = UpdateTransferDelegate(onProgress: progress)
        do {
            let (temporary, response) = try await session.download(for: request(for: url), delegate: delegate)
            try Self.check(response)
            let size = (try? temporary.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard size > 0, size <= Self.maximumDownloadBytes else { throw UpdateError.tooLarge }
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: temporary, to: destination)
        } catch let error as UpdateError {
            throw error
        } catch {
            throw delegate.didExceedLimit ? .tooLarge : .network(error.localizedDescription)
        }
    }

    private func request(for url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if url.host?.lowercased() == "api.github.com" {
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        }
        return request
    }

    private static func check(_ response: URLResponse) throws(UpdateError) {
        guard let http = response as? HTTPURLResponse else { throw .badResponse("No HTTP answer.") }
        switch http.statusCode {
        case 200..<300: return
        case 403 where http.value(forHTTPHeaderField: "x-ratelimit-remaining") == "0": throw .rateLimited
        case 429: throw .rateLimited
        default: throw .badResponse("Status \(http.statusCode).")
        }
    }
}

final class UpdateTransferDelegate: NSObject, URLSessionDownloadDelegate, Sendable {
    private let onProgress: @Sendable (Double) -> Void
    private let exceededLimit = Mutex(false)
    private let lastPercent = Mutex(-1)

    var didExceedLimit: Bool { exceededLimit.withLock { $0 } }

    init(onProgress: @escaping @Sendable (Double) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
    ) async -> URLRequest? {
        guard let target = request.url, UpdateHostPolicy.allows(target) else { return nil }
        return request
    }

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        if totalBytesWritten > Int64(HardenedUpdateNetwork.maximumDownloadBytes) {
            exceededLimit.withLock { $0 = true }
            downloadTask.cancel()
            return
        }
        guard totalBytesExpectedToWrite > 0 else { return }
        let fraction = min(1, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
        let percent = Int(fraction * 100)
        let isNew = lastPercent.withLock { last in
            guard percent > last else { return false }
            last = percent
            return true
        }
        if isNew { onProgress(fraction) }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}
}
