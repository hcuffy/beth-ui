import Foundation

public enum AgentReplyPolicy {
    public static func refusal(for message: String) -> String? {
        if message.isEmpty { return "There is nothing to send." }
        if SecretDetector.containsSecretLikeValue(message) { return "The text looks like it contains a secret, so Beth will not send it." }
        if !HerdrClient.isValidPrompt(message) { return "The text cannot be sent as one line that does not start with a dash." }
        return nil
    }
}
