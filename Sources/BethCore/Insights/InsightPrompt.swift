import Foundation

public enum InsightPrompt {
    public static func text(for insight: Insight) -> String {
        var lines = [
            "Beth, a Mac app, found a possible improvement in my work. Suggestion type: \(insight.kind.title).",
            "Title: \(insight.title)",
            InsightEvidenceText.line(insight.evidence) + ".",
        ]
        if !insight.evidence.examples.isEmpty {
            lines.append("Short examples:")
            lines += insight.evidence.examples.map { "- \($0)" }
        }
        lines.append("")
        lines.append(task(for: insight))
        lines.append("")
        lines.append(
            "The numbers and labels above are counts and short labels from Beth, not full text. Propose the change and show it to me. Do not apply, write or run anything until I approve."
        )
        return lines.joined(separator: "\n")
    }

    public static func isAllowed(_ insight: Insight) -> Bool {
        !SecretDetector.containsSecretLikeValue(text(for: insight))
    }

    private static func task(for insight: Insight) -> String {
        switch insight.kind {
        case .createSkill:
            "Draft a Claude Code skill (SKILL.md) for this repeated request. Include a name, a short description of when to use it, and the steps."
        case .adjustSkill:
            "The skill named in the title needs a change. Look at it, explain what likely goes wrong, and draft a revised SKILL.md or a merge or split."
        case .removeSkill:
            "The skill named in the title seems unused. Check whether it is still needed and tell me if I should remove it. Do not delete it."
        case .automateStep:
            "Suggest a concrete way to automate this step, for example a Makefile target, a git hook or a script, and draft it."
        case .fixRecurringFailure:
            "Find the likely cause of this recurring failure and propose a concrete fix with the exact change."
        case .repeatedWorkflow:
            "These steps keep repeating across my sessions. Draft a reusable skill or workflow (a SKILL.md, slash command or script) that covers the whole sequence, with a name, when to use it, and the steps."
        case .recurringCorrection:
            "I keep correcting my agents on this. Propose where to encode the rule: a line in AGENTS.md, a lint rule, or a skill update. Show the exact text or change."
        case .failureGuardrail:
            "This command keeps failing or stalling my sessions. Propose a guardrail: a pre-check, a Makefile target, a git hook or a fix for the root cause, with the exact change."
        case .periodicCheck:
            "I repeat this check on many days. Turn it into a routine: draft a script or scheduled task that runs it, and say how I would review its result."
        case .installApp:
            "The tool named in the title could help with this. Explain how it would help and the exact steps to install and set it up."
        }
    }
}
