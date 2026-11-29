import Foundation

public enum CustomSecretPolicy {
    public static func isSecret(name: String, value: String) -> Bool {
        guard !value.isEmpty else { return false }
        return SecretDetector.isSecretLikeName(name) || SecretDetector.isSecretLikeValue(value)
    }

    public static func secretArgumentIndices(_ arguments: [String]) -> Set<Int> {
        let indices = SecretDetector.secretArgumentIndices(arguments)
        return indices.filter { index in
            let argument = arguments[index]
            return !argument.isEmpty && !(argument.hasPrefix("-") && argument.hasSuffix("="))
        }
    }

    public static func plainViolation(in account: CustomAccount) -> String? {
        switch account.kind {
        case .service(let config):
            return SecretDetector.isSecretLikeValue(config.baseUrl) ? "base URL" : nil
        case .mcp(let config):
            switch config.transport {
            case .stdio(_, let arguments, let environment):
                return entryViolation(environment, label: "environment variable") ?? argumentViolation(arguments)
            case .http(let url, let headers):
                if SecretDetector.isSecretLikeValue(url) { return "URL" }
                return entryViolation(headers, label: "header")
            }
        }
    }

    private static func entryViolation(_ entries: [CustomEntry], label: String) -> String? {
        for entry in entries {
            guard case .plain(let value) = entry.value, isSecret(name: entry.name, value: value) else { continue }
            return "\(label) \(entry.name)"
        }
        return nil
    }

    private static func argumentViolation(_ arguments: [CustomArgument]) -> String? {
        let values = arguments.map { argument -> String in
            if case .plain(let text) = argument { text } else { "" }
        }
        guard let index = secretArgumentIndices(values).min() else { return nil }
        return "argument \(index + 1)"
    }
}

public struct CustomSecretMigrationResult: Equatable, Sendable {
    public var accounts: [CustomAccount]
    public var secrets: [String: String]
}

public enum CustomSecretMigration {
    public static func migrate(_ accounts: [CustomAccount]) -> CustomSecretMigrationResult {
        var secrets: [String: String] = [:]
        let migrated = accounts.map { account -> CustomAccount in
            guard case .mcp(var config) = account.kind else { return account }
            switch config.transport {
            case .stdio(let command, let arguments, let environment):
                let entries = convert(environment, owner: ("env", account.id), secrets: &secrets)
                let converted = convert(arguments, accountId: account.id, secrets: &secrets)
                config.transport = .stdio(command: command, arguments: converted, environment: entries)
            case .http(let url, let headers):
                config.transport = .http(url: url, headers: convert(headers, owner: ("header", account.id), secrets: &secrets))
            }
            var changed = account
            changed.kind = .mcp(config)
            return changed
        }
        return CustomSecretMigrationResult(accounts: migrated, secrets: secrets)
    }

    private static func convert(
        _ entries: [CustomEntry], owner: (scope: String, accountId: UUID), secrets: inout [String: String]
    ) -> [CustomEntry] {
        let (scope, accountId) = owner
        return entries.map { entry in
            guard case .plain(let value) = entry.value, CustomSecretPolicy.isSecret(name: entry.name, value: value) else { return entry }
            let reference = CustomAccountKeys.entry(for: accountId, scope: scope, name: entry.name)
            secrets[reference] = value
            return CustomEntry(name: entry.name, value: .secret(reference: reference))
        }
    }

    private static func convert(_ arguments: [CustomArgument], accountId: UUID, secrets: inout [String: String]) -> [CustomArgument] {
        let values = arguments.map { argument -> String in
            if case .plain(let text) = argument { text } else { "" }
        }
        let indices = CustomSecretPolicy.secretArgumentIndices(values)
        return arguments.enumerated().map { index, argument in
            guard indices.contains(index), case .plain(let value) = argument else { return argument }
            let reference = CustomAccountKeys.entry(for: accountId, scope: "arg", name: "\(index)")
            secrets[reference] = value
            return .secret(reference: reference)
        }
    }
}
