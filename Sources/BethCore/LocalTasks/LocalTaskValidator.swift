import Foundation

public enum LocalTaskValidationError: Error, Equatable, Sendable {
    case emptyTitle
    case titleTooLong
    case noteTooLong
    case secretLike

    public var message: String {
        switch self {
        case .emptyTitle: "The title is empty."
        case .titleTooLong: "The title is longer than \(LocalTaskValidator.titleLimit) characters."
        case .noteTooLong: "The note is longer than \(LocalTaskValidator.noteLimit) characters."
        case .secretLike: "The task looks like it contains a secret, so it was not saved."
        }
    }
}

public enum LocalTaskValidator {
    public static let titleLimit = 200
    public static let noteLimit = 2000
    public static let maximumTasks = 500

    public static func validated(_ draft: LocalTaskDraft) throws(LocalTaskValidationError) -> LocalTaskDraft {
        let title = ControlCharacterSanitizer.singleLine(draft.title).split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        guard !title.isEmpty else { throw .emptyTitle }
        guard title.count <= titleLimit else { throw .titleTooLong }
        let note = draft.note.map { ControlCharacterSanitizer.sanitized($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        if let note, note.count > noteLimit { throw .noteTooLong }
        let cleanedNote = note?.isEmpty == true ? nil : note
        guard !SecretDetector.containsSecretLikeValue(title), !SecretDetector.containsSecretLikeValue(cleanedNote ?? "") else {
            throw .secretLike
        }
        return LocalTaskDraft(title: title, note: cleanedNote, origin: draft.origin)
    }
}
