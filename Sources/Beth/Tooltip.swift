import SwiftUI

enum TooltipSettings {
    static let key = "showTooltips"
}

private struct TooltipModifier: ViewModifier {
    @AppStorage(TooltipSettings.key) private var isShown = true
    let text: String

    func body(content: Content) -> some View {
        content.help(isShown ? text : "")
    }
}

extension View {
    func tooltip(_ text: String) -> some View {
        modifier(TooltipModifier(text: text))
    }
}
