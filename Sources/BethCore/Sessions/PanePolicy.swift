import Foundation

public enum PanePolicy {
    public static let ambiguousMessage = "Beth cannot tell which herdr pane belongs to this agent, because more than one runs in its folder."
    public static let movedMessage = "The agent is no longer in the same herdr pane."

    public static func replyRefusal(for snapshot: SessionSnapshot?, paneId: String) -> String? {
        if snapshot?.isPaneAmbiguous == true { return "\(ambiguousMessage) Nothing was sent." }
        guard let snapshot, snapshot.paneId == paneId else { return "\(movedMessage) Nothing was sent." }
        return nil
    }
}
