import Foundation
import Testing

@testable import BethCore

struct TimerNoteTests {
    private func item(title: String, url: String = "https://example.com/example/app/issues/12") -> WorkItem {
        WorkItem(source: .github, kind: .issue, identifier: "#12", title: title, url: URL(string: url) ?? URL(fileURLWithPath: "/"))
    }

    @Test func noteIsIdentifierTitleAndLink() {
        #expect(TimerNote.make(for: item(title: "Fix login")) == "#12 Fix login (https://example.com/example/app/issues/12)")
    }

    @Test func longTitleIsCutSoTheLinkStaysWhole() {
        let note = TimerNote.make(for: item(title: String(repeating: "a", count: 400)))
        #expect(note.count == TimerNote.characterLimit)
        #expect(note.hasSuffix(" (https://example.com/example/app/issues/12)"))
        #expect(note.hasPrefix("#12 aaa"))
    }

    @Test func linkTooLongForTheLimitIsLeftOut() {
        let note = TimerNote.make(for: item(title: "Fix login", url: "https://example.com/" + String(repeating: "p", count: 300)))
        #expect(note == "#12 Fix login")
    }

    @Test func controlCharactersAreRemoved() {
        #expect(!TimerNote.make(for: item(title: "a\nb\u{7}c")).contains("\n"))
        #expect(TimerNote.limited(String(repeating: "x", count: 500)).count == TimerNote.characterLimit)
    }
}
