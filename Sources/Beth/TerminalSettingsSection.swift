import BethCore
import SwiftUI

struct TerminalSettingsSection: View {
    @Bindable var display: DisplayPreferences

    var body: some View {
        Section("Terminal") {
            Picker("Terminal appearance", selection: $display.terminalAppearance) {
                ForEach(TerminalAppearance.allCases) { appearance in Text(appearance.title).tag(appearance) }
            }
            .tooltip("Follow system uses a light terminal in light mode and a dark one in dark mode.")
            Stepper(value: $display.terminalFontSize, in: TerminalStyle.fontSizeRange, step: 1) {
                LabeledContent("Terminal font size", value: "\(Int(display.terminalFontSize)) pt")
            }
            .tooltip("Changes apply to open terminals right away. Running commands and scrollback are not touched.")
        }
    }
}
