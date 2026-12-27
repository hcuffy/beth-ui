import Foundation

public enum PushToTalkKey: String, CaseIterable, Identifiable, Sendable {
    case rightOption
    case rightCommand
    case rightControl
    case rightShift

    public var id: String { rawValue }

    public var keyCode: UInt16 {
        switch self {
        case .rightOption: 61
        case .rightCommand: 54
        case .rightControl: 62
        case .rightShift: 60
        }
    }

    public var deviceMask: UInt {
        switch self {
        case .rightOption: 0x40
        case .rightCommand: 0x10
        case .rightControl: 0x2000
        case .rightShift: 0x04
        }
    }

    public var title: String {
        switch self {
        case .rightOption: "Right ⌥ (Option)"
        case .rightCommand: "Right ⌘ (Command)"
        case .rightControl: "Right ⌃ (Control)"
        case .rightShift: "Right ⇧ (Shift)"
        }
    }
}

public enum PushToTalkSignal: Equatable, Sendable {
    case began
    case ended
    case tapped
    case cancelled
}

public struct PushToTalkTracker: Sendable {
    public static let defaultMinimumHold: TimeInterval = 0.3

    public var key: PushToTalkKey
    public var minimumHold: TimeInterval
    private var pressedAt: Date?
    private var isCancelled = false

    public init(key: PushToTalkKey, minimumHold: TimeInterval = PushToTalkTracker.defaultMinimumHold) {
        self.key = key
        self.minimumHold = minimumHold
    }

    public var isHeld: Bool { pressedAt != nil }

    public var isWatchingForChord: Bool { isHeld && !isCancelled }

    public mutating func handle(keyCode: UInt16, rawFlags: UInt, at date: Date) -> PushToTalkSignal? {
        guard keyCode == key.keyCode else { return nil }
        let isDown = rawFlags & key.deviceMask != 0
        if isDown {
            guard pressedAt == nil else { return nil }
            pressedAt = date
            return .began
        }
        guard let start = pressedAt else { return nil }
        let wasCancelled = isCancelled
        reset()
        guard !wasCancelled else { return nil }
        return date.timeIntervalSince(start) >= minimumHold ? .ended : .tapped
    }

    public mutating func handleKeyDown() -> PushToTalkSignal? {
        guard isHeld, !isCancelled else { return nil }
        isCancelled = true
        return .cancelled
    }

    public mutating func reset() {
        pressedAt = nil
        isCancelled = false
    }
}
