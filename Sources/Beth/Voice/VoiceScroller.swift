import AppKit
import BethCore

@MainActor
enum VoiceScroller {
    static let nothingToScroll = "Nothing to scroll."

    static func scroll(_ scroll: VoiceScroll, prefersTopmost: Bool) -> Bool {
        guard let window = targetWindow(), let content = window.contentView else { return false }
        let views = scrollViews(in: content)
        let focused = window.firstResponder as? NSView
        let candidates = views.map { view in
            var candidate = VoiceScrollCandidate(
                area: view.visibleRect.width * view.visibleRect.height, hasFocus: focused?.isDescendant(of: view) == true)
            candidate.canScroll = metrics(of: view)?.canScroll == true
            return candidate
        }
        guard let index = VoiceScrollCandidate.pick(candidates, prefersTopmost: prefersTopmost) else { return false }
        apply(scroll, to: views[index])
        return true
    }

    private static func targetWindow() -> NSWindow? {
        let application = NSApplication.shared
        let key = application.keyWindow.flatMap { $0 is NSPanel && $0.sheetParent == nil ? nil : $0 }
        var window = application.modalWindow ?? key ?? MainWindowReference.window.flatMap { $0.isVisible ? $0 : nil }
        while let sheet = window?.attachedSheet { window = sheet }
        return window
    }

    private static func scrollViews(in view: NSView) -> [NSScrollView] {
        guard !view.isHidden else { return [] }
        let own = (view as? NSScrollView).map { $0.visibleRect.isEmpty ? [] : [$0] } ?? []
        return own + view.subviews.flatMap { scrollViews(in: $0) }
    }

    private static func metrics(of view: NSScrollView) -> VoiceScrollMetrics? {
        guard let document = view.documentView else { return nil }
        let clip = view.contentView
        let visible = clip.bounds.height
        let origin = clip.bounds.minY - document.frame.minY
        let offset = document.isFlipped ? origin : document.frame.height - visible - origin
        var metrics = VoiceScrollMetrics(offset: offset, visible: visible, content: document.frame.height)
        metrics.leadingInset = view.contentInsets.top
        metrics.trailingInset = view.contentInsets.bottom
        return metrics
    }

    private static func apply(_ scroll: VoiceScroll, to view: NSScrollView) {
        guard let document = view.documentView, let metrics = metrics(of: view) else { return }
        let clip = view.contentView
        let target = metrics.target(for: scroll)
        let origin = document.isFlipped ? target : document.frame.height - clip.bounds.height - target
        clip.scroll(to: NSPoint(x: clip.bounds.minX, y: origin + document.frame.minY))
        view.reflectScrolledClipView(clip)
    }
}
