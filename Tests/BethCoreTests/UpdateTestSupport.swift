import BethCore
import Foundation
import Synchronization

struct FakeUpdateNetwork: UpdateNetwork {
    let listing: Data
    let signature: Data
    let image: Data
    var listingFails = false
    let log = UpdateRequestLog()

    func fetch(_ url: URL) async throws(UpdateError) -> Data {
        log.record(url)
        if listingFails { throw .network("offline") }
        return url.lastPathComponent.hasSuffix(".sig") ? signature : listing
    }

    func download(_ url: URL, to destination: URL, progress: @escaping @Sendable (Double) -> Void) async throws(UpdateError) {
        log.record(url)
        progress(0.5)
        do {
            try image.write(to: destination)
        } catch {
            throw .network("write failed")
        }
    }
}

final class UpdateRequestLog: Sendable {
    private let storage = Mutex<[URL]>([])

    var urls: [URL] { storage.withLock { $0 } }

    func record(_ url: URL) {
        storage.withLock { $0.append(url) }
    }
}

enum UpdateFixtures {
    static let repository = "example/beth"

    static func asset(tag: String, name: String) -> String {
        """
        {"name": "\(name)", "size": 1000,
         "browser_download_url": "https://github.com/\(repository)/releases/download/\(tag)/\(name)"}
        """
    }

    static func release(tag: String, prerelease: Bool = false, draft: Bool = false, withSignature: Bool = true) -> String {
        let name = "Beth-\(tag.dropFirst()).dmg"
        var assets = [asset(tag: tag, name: name)]
        if withSignature { assets.append(asset(tag: tag, name: name + ".sig")) }
        return """
            {"tag_name": "\(tag)", "draft": \(draft), "prerelease": \(prerelease),
             "html_url": "https://github.com/\(repository)/releases/tag/\(tag)",
             "body": "Notes for \(tag)", "published_at": "2026-12-01T10:00:00Z",
             "assets": [\(assets.joined(separator: ","))]}
            """
    }

    static func listing(_ releases: [String]) -> Data {
        Data("[\(releases.joined(separator: ","))]".utf8)
    }

    static func source(version: String = "0.1.0", publicKey: Data? = nil, bundleUrl: URL = URL(fileURLWithPath: "/Applications/Beth.app"))
        -> UpdateSource
    {
        UpdateSource(
            repository: repository, publicKey: publicKey, currentVersion: AppVersion(version), bundleIdentifier: "example.beth",
            bundleUrl: bundleUrl)
    }
}
