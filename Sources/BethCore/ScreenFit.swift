import Foundation

public enum ScreenFit {
    public static let preferredWindowMinimum = CGSize(width: 980, height: 600)
    static let windowChromeHeight: CGFloat = 52
    static let panelMargin: CGFloat = 48
    static let smallestScrollHeight: CGFloat = 120

    public static func windowMinimum(visible: CGSize?) -> CGSize {
        guard let visible else { return preferredWindowMinimum }
        return CGSize(
            width: min(preferredWindowMinimum.width, visible.width),
            height: max(0, min(preferredWindowMinimum.height, visible.height - windowChromeHeight)))
    }

    public static func panelScrollHeight(content: CGFloat, footer: CGFloat, visible: CGFloat?) -> CGFloat {
        guard let visible else { return content }
        return min(content, max(visible - footer - panelMargin, smallestScrollHeight))
    }
}
