import Foundation

enum ConnectorToolArguments {
    static let addTaskKeys: Set<String> = ["title", "note"]

    static func addTask(_ arguments: JsonValue?, clientName: String? = nil) throws(ConnectorToolError) -> LocalTaskDraft {
        guard let object = arguments?.objectValue else { throw .invalidArguments("The arguments must be an object.") }
        guard object.keys.allSatisfy({ addTaskKeys.contains($0) }) else { throw .invalidArguments("Only title and note are allowed.") }
        guard let titleValue = object["title"] else { throw .invalidArguments("The title is required.") }
        guard let title = titleValue.stringValue else { throw .invalidArguments("The title must be a string.") }
        var note: String?
        if let noteValue = object["note"] {
            guard let text = noteValue.stringValue else { throw .invalidArguments("The note must be a string.") }
            note = text
        }
        return LocalTaskDraft(title: title, note: note, origin: LocalTaskOrigin(clientName: clientName))
    }
}
