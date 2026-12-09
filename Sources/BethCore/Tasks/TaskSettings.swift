import Foundation
import Observation

@MainActor
@Observable
public final class TaskSettings {
    private static let labelRulesKey = "taskLabelRules"
    private static let sortKey = "taskSort"
    private static let sortReversedKey = "taskSortReversed"

    private static let assistantKey = "taskAssistantEnabled"

    @ObservationIgnored private let userDefaults: UserDefaults

    public var isAssistantEnabled: Bool {
        didSet { userDefaults.set(isAssistantEnabled, forKey: Self.assistantKey) }
    }

    public var labelRules: [LabelRule] {
        didSet { userDefaults.set(try? JSONEncoder().encode(labelRules), forKey: Self.labelRulesKey) }
    }

    public var sort: TaskSort {
        didSet { userDefaults.set(sort.rawValue, forKey: Self.sortKey) }
    }

    public var isSortReversed: Bool {
        didSet { userDefaults.set(isSortReversed, forKey: Self.sortReversedKey) }
    }

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        isAssistantEnabled = userDefaults.bool(forKey: Self.assistantKey)
        labelRules =
            userDefaults.data(forKey: Self.labelRulesKey).flatMap { try? JSONDecoder().decode([LabelRule].self, from: $0) } ?? LabelRule.defaults
        sort = userDefaults.string(forKey: Self.sortKey).flatMap(TaskSort.init(rawValue:)) ?? .updated
        isSortReversed = userDefaults.bool(forKey: Self.sortReversedKey)
    }

    @discardableResult
    public func addRule(named name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !labelRules.contains(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) else { return false }
        labelRules.append(LabelRule(name: trimmed, color: .purple))
        return true
    }

    public func removeRule(id: UUID) {
        labelRules.removeAll { $0.id == id }
    }

    public func moveRule(id: UUID, offset: Int) {
        guard let index = labelRules.firstIndex(where: { $0.id == id }) else { return }
        let target = index + offset
        guard labelRules.indices.contains(target) else { return }
        labelRules.swapAt(index, target)
    }

    public func resetRules() {
        labelRules = LabelRule.defaults
    }
}
