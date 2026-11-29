import Foundation

extension SlackClient {
    func displayName(forUserId id: String?, fallback: String? = nil) async throws -> String {
        let fallbackName = ControlCharacterSanitizer.singleLine(fallback ?? "")
        guard let id, !id.isEmpty else { return fallbackName.isEmpty ? "Unknown" : fallbackName }
        if let cached = users.name(for: id) { return cached }
        let info: SlackUserInfoWire
        do {
            info = try await call("users.info", query: ["user": id])
        } catch let error as SlackError where !error.isFatalForBatch && !Self.isScopeProblem(error) {
            return fallbackName.isEmpty ? "Unknown" : fallbackName
        }
        let candidates = [info.user.profile?.displayName, info.user.profile?.realName, info.user.realName, info.user.name]
        let chosen = candidates.compactMap { $0.map(ControlCharacterSanitizer.singleLine) }.first { !$0.isEmpty }
        let name = String((chosen ?? "Unknown").prefix(80))
        users.store(name, for: id)
        return name
    }

    func readableText(_ raw: String?) async throws -> String {
        guard let raw, !raw.isEmpty else { return "" }
        let ids = Array(SlackMarkup.mentionedUserIds(in: raw).prefix(Self.mentionNameLimit))
        for id in ids where users.name(for: id) == nil { _ = try await displayName(forUserId: id) }
        var names = users.known(ids).compactMapValues { $0 }
        names = names.filter { $0.value != "Unknown" }
        return SlackMarkup.plainText(raw, names: names)
    }
}
