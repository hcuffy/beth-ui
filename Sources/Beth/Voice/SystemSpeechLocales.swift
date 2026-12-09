import Foundation
import Speech

enum SystemSpeechLocales {
    static var identifiers: [String] {
        SFSpeechRecognizer.supportedLocales().map(\.identifier)
    }
}
