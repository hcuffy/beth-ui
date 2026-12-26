public enum VoiceCancelNotice {
    public static func message(isStartTaskRunning: Bool, isModalOpen: Bool) -> String {
        if isStartTaskRunning { return "Wait for it to finish." }
        return isModalOpen ? "Close this one by hand." : "Nothing to cancel."
    }
}
