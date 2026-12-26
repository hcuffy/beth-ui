public enum VoiceScroll: CaseIterable, Sendable {
    case up
    case down
    case top
    case bottom
}

public struct VoiceScrollMetrics: Equatable, Sendable {
    public var offset: Double
    public var visible: Double
    public var content: Double
    public var leadingInset: Double = 0
    public var trailingInset: Double = 0

    public init(offset: Double, visible: Double, content: Double) {
        self.offset = offset
        self.visible = visible
        self.content = content
    }

    private var lowest: Double { -leadingInset }
    private var highest: Double { max(content + trailingInset - visible, lowest) }

    public var canScroll: Bool { highest - lowest > 1 }

    public func target(for scroll: VoiceScroll) -> Double {
        let page = visible * 0.8
        let wanted =
            switch scroll {
            case .up: offset - page
            case .down: offset + page
            case .top: lowest
            case .bottom: highest
            }
        return min(max(wanted, lowest), highest)
    }
}

public struct VoiceScrollCandidate: Equatable, Sendable {
    public var area: Double
    public var hasFocus: Bool
    public var canScroll = true

    public init(area: Double, hasFocus: Bool) {
        self.area = area
        self.hasFocus = hasFocus
    }

    public static func pick(_ candidates: [VoiceScrollCandidate], prefersTopmost: Bool) -> Int? {
        if prefersTopmost { return candidates.indices.last.flatMap { candidates[$0].canScroll ? $0 : nil } }
        let scrollable = candidates.indices.filter { candidates[$0].canScroll }
        if let focused = scrollable.first(where: { candidates[$0].hasFocus }) { return focused }
        return scrollable.max { candidates[$0].area < candidates[$1].area }
    }
}
