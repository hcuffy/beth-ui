import Foundation
import Observation

public enum LocalTaskError: Error, Equatable, Sendable {
    case invalid(LocalTaskValidationError)
    case tooManyTasks
    case storage

    public var message: String {
        switch self {
        case .invalid(let error): error.message
        case .tooManyTasks: "There are already \(LocalTaskValidator.maximumTasks) open tasks in Beth."
        case .storage: "The task could not be saved."
        }
    }
}

@MainActor
@Observable
public final class LocalTasksStore {
    public private(set) var tasks: [LocalTask] = []

    @ObservationIgnored private let storage: LocalTaskStorage?

    @ObservationIgnored private var isLoaded = false

    public init(storage: LocalTaskStorage? = nil) {
        self.storage = storage
    }

    public func load() {
        guard !isLoaded else { return }
        isLoaded = true
        tasks = Self.sorted(storage?.load() ?? [])
    }

    @discardableResult
    public func add(_ draft: LocalTaskDraft, now: Date = Date()) throws(LocalTaskError) -> LocalTask {
        load()
        let cleaned: LocalTaskDraft
        do {
            cleaned = try LocalTaskValidator.validated(draft)
        } catch {
            throw .invalid(error)
        }
        guard tasks.count < LocalTaskValidator.maximumTasks else { throw .tooManyTasks }
        let task = LocalTask(title: cleaned.title, note: cleaned.note, createdAt: now, origin: cleaned.origin)
        var updated = tasks
        updated.insert(task, at: Self.insertionIndex(of: task, in: updated))
        try persist(updated)
        return task
    }

    public func complete(id: String) {
        load()
        guard tasks.contains(where: { $0.id == id }) else { return }
        try? persist(tasks.filter { $0.id != id })
    }

    private func persist(_ updated: [LocalTask]) throws(LocalTaskError) {
        do {
            try storage?.save(updated)
        } catch {
            throw .storage
        }
        tasks = updated
    }

    private static func sorted(_ tasks: [LocalTask]) -> [LocalTask] {
        tasks.sorted(by: isOrderedBefore)
    }

    private static func isOrderedBefore(_ left: LocalTask, _ right: LocalTask) -> Bool {
        left.createdAt != right.createdAt ? left.createdAt > right.createdAt : left.id < right.id
    }

    private static func insertionIndex(of task: LocalTask, in sortedTasks: [LocalTask]) -> Int {
        var low = 0
        var high = sortedTasks.count
        while low < high {
            let middle = (low + high) / 2
            if isOrderedBefore(sortedTasks[middle], task) {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low
    }
}
