import Foundation

struct GitHubReleaseParser: Sendable {
    static let maximumNotesLength = 4000

    let repository: String

    func parse(_ data: Data) throws(UpdateError) -> [UpdateRelease] {
        let entries: [Entry]
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            entries = try decoder.decode([Entry].self, from: data)
        } catch {
            throw .badResponse("The release list could not be read.")
        }
        return entries.compactMap(release(from:))
    }

    private func release(from entry: Entry) -> UpdateRelease? {
        guard !entry.draft, let version = AppVersion(entry.tagName), entry.tagName == "v\(version)",
            let pageUrl = URL(string: entry.htmlUrl), isRepositoryPage(pageUrl)
        else { return nil }
        let diskImageName = "Beth-\(version).dmg"
        return UpdateRelease(
            version: version,
            tag: entry.tagName,
            isPrerelease: entry.prerelease || version.isPrerelease,
            pageUrl: pageUrl,
            notes: String((entry.body ?? "").prefix(Self.maximumNotesLength)),
            publishedAt: entry.publishedAt,
            diskImage: asset(named: diskImageName, in: entry),
            signature: asset(named: diskImageName + ".sig", in: entry)
        )
    }

    private func asset(named name: String, in entry: Entry) -> UpdateAsset? {
        guard let match = entry.assets.first(where: { $0.name == name }), let url = URL(string: match.browserDownloadUrl),
            url.scheme == "https", url.host?.lowercased() == "github.com", url.query == nil,
            url.path == "/\(repository)/releases/download/\(entry.tagName)/\(name)", match.size > 0
        else { return nil }
        return UpdateAsset(name: name, url: url, size: match.size)
    }

    private func isRepositoryPage(_ url: URL) -> Bool {
        url.scheme == "https" && url.host?.lowercased() == "github.com" && url.path.hasPrefix("/\(repository)/")
    }

    private struct Entry: Decodable {
        let tagName: String
        let draft: Bool
        let prerelease: Bool
        let htmlUrl: String
        let body: String?
        let publishedAt: Date?
        let assets: [Asset]

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case draft, prerelease, body, assets
            case htmlUrl = "html_url"
            case publishedAt = "published_at"
        }
    }

    private struct Asset: Decodable {
        let name: String
        let browserDownloadUrl: String
        let size: Int

        enum CodingKeys: String, CodingKey {
            case name, size
            case browserDownloadUrl = "browser_download_url"
        }
    }
}
