import AppKit
import BethCore
import SwiftUI

struct HelpCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .help) {
            Button("Beth Help") {
                let manual = ManualLocation(bundled: Bundle.main.url(forResource: "MANUAL", withExtension: "md"))
                manual.open { NSWorkspace.shared.open($0) }
            }
        }
    }
}
