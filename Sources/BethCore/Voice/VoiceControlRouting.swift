public struct VoiceControlSurroundings: Equatable, Sendable {
    public var isAppActive: Bool
    public var isModalOpen: Bool
    public var isReplyPending: Bool

    public init(isAppActive: Bool, isModalOpen: Bool = false, isReplyPending: Bool = false) {
        self.isAppActive = isAppActive
        self.isModalOpen = isModalOpen
        self.isReplyPending = isReplyPending
    }
}

public enum VoiceControlIgnoreReason: Equatable, Sendable {
    case notFrontmost
    case modalOpen

    public var message: String {
        switch self {
        case .notFrontmost: "Ignored. Beth is not in front."
        case .modalOpen: "Ignored. A sheet or dialog is open."
        }
    }
}

public enum VoiceControlRoute: Equatable, Sendable {
    case stop
    case showBeth
    case control(VoiceAction)
    case direct(VoiceAction)
    case command(String)
    case ignore(VoiceControlIgnoreReason)

    public static func resolve(_ text: String, language: SpeechLanguage, surroundings: VoiceControlSurroundings) -> VoiceControlRoute {
        let control = VoiceGrammar.control(text, language: language)
        if control == .stopListening { return .stop }
        let parsed = VoiceGrammar.parse(text, items: [], language: language)
        let isShowBeth = parsed == .action(.showBeth)
        guard surroundings.isAppActive else { return isShowBeth ? .showBeth : .ignore(.notFrontmost) }
        if surroundings.isModalOpen {
            if let control, control == .cancel || (control == .confirm && surroundings.isReplyPending) { return .control(control) }
            if case .action(.scroll(let scroll)) = parsed { return .direct(.scroll(scroll)) }
            return .ignore(.modalOpen)
        }
        if isShowBeth { return .showBeth }
        if let control { return .control(control) }
        switch parsed {
        case .action(.scroll(let scroll)): return .direct(.scroll(scroll))
        case .action(.typeText(let typed)): return .direct(.typeText(typed))
        default: return .command(text)
        }
    }
}
