import Foundation

extension CustomAccountDraft {
    public var secretWarnings: [CustomDraftField: String] {
        switch kind {
        case .service: [:]
        case .mcpStdio: entryWarnings(environment, label: "variable").merging(argumentWarnings) { first, _ in first }
        case .mcpHttp: entryWarnings(headers, label: "header")
        }
    }

    public mutating func storeInKeychain(field: CustomDraftField) {
        guard case .entry(let entryId) = field else { return }
        for index in environment.indices where environment[index].id == entryId { environment[index].isSecret = true }
        for index in headers.indices where headers[index].id == entryId { headers[index].isSecret = true }
        for index in argumentEntries.indices where argumentEntries[index].id == entryId { argumentEntries[index].isSecret = true }
    }

    public mutating func storeAllInKeychain() {
        for field in secretWarnings.keys { storeInKeychain(field: field) }
    }

    private func entryWarnings(_ entries: [CustomDraftEntry], label: String) -> [CustomDraftField: String] {
        var found: [CustomDraftField: String] = [:]
        for entry in entries where !entry.isSecret && CustomSecretPolicy.isSecret(name: entry.name, value: entry.value) {
            found[.entry(entry.id)] = "This \(label) looks like a token or secret. Store it in the Keychain."
        }
        return found
    }

    private var argumentWarnings: [CustomDraftField: String] {
        let values = argumentEntries.map { $0.isSecret ? "" : $0.value }
        var found: [CustomDraftField: String] = [:]
        for index in CustomSecretPolicy.secretArgumentIndices(values) where !argumentEntries[index].isSecret {
            found[.entry(argumentEntries[index].id)] = "This argument looks like a token or secret. Store it in the Keychain."
        }
        return found
    }
}
