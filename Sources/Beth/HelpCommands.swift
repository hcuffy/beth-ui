import AppKit
import BethCore
import SwiftUI

struct HelpCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .help) {
            Button("Beth Help") {
                open(ManualLocation(bundled: Bundle.main.url(forResource: "MANUAL", withExtension: "md")))
            }
        }
    }

    private func open(_ manual: ManualLocation) {
        if let bundled = manual.bundled, NSWorkspace.shared.open(bundled) { return }
        NSWorkspace.shared.open(manual.online)
    }
}
