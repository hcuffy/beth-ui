import Testing

@testable import BethCore

struct AppShortcutTests {
    @Test func everyShortcutHasATooltipThatNamesItsKeys() {
        for shortcut in AppShortcut.allCases {
            #expect(!shortcut.title.isEmpty)
            #expect(shortcut.tooltip.hasSuffix("(\(shortcut.keys))"))
        }
    }

    @Test func contextFreeShortcutsAreOfferedInThePalette() {
        let inPalette = AppShortcut.allCases.filter(\.isInPalette)
        #expect(inPalette == [.toggleTerminal, .newTerminalTab, .closeTerminalTab, .refreshTasks])
    }

    @Test func keysAreUniquePerContextFreeShortcut() {
        let keys = AppShortcut.allCases.filter { $0 != .nextConflict && $0 != .previousConflict }.map(\.keys)
        #expect(Set(keys).count == keys.count)
    }
}
