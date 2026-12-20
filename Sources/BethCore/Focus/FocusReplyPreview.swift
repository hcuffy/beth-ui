import Foundation

public struct FocusReplyPreview: Equatable, Sendable {
    public var text: String
    public var usesSampleTask: Bool
}

extension FocusStore {
    static let sampleTaskName = "Example task"

    public var replyPreview: FocusReplyPreview {
        let live = timerProblem == nil ? timerState : FocusTimerState.stopped
        var usesSample = false
        var timer = live
        if case .stopped = live {
            usesSample = true
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = dependencies.timeZone
            let start = calendar.date(bySettingHour: 9, minute: 30, second: 0, of: dependencies.now())
            timer = .running(taskName: Self.sampleTaskName, startTime: start)
        }
        let text = FocusReplyTemplate.text(for: replyContext(timer: timer, ownerName: context?.ownerName))
        return FocusReplyPreview(text: text, usesSampleTask: usesSample && settings.focusIncludesTaskName)
    }

    func replyContext(timer: FocusTimerState, ownerName: String?) -> FocusReplyContext {
        var replyContext = FocusReplyContext(timer: timer, ownerName: ownerName, timeZone: dependencies.timeZone)
        replyContext.locale = dependencies.locale
        replyContext.pronoun = settings.focusReply.pronoun
        replyContext.customTemplate = settings.focusReply.customTemplate
        replyContext.includesTaskName = settings.focusIncludesTaskName
        return replyContext
    }
}
