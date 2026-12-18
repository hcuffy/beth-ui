import BethCore
import Foundation
import Testing

@testable import BethCore

struct SessionContentSearchTests {
    private func search(_ query: String, lines: [String] = SessionSearchFixtures.conversation) async -> (SessionSearchResults, SessionSnapshot) {
        let directory = SessionFixtures.makeTemporaryDirectory()
        let snapshot = SessionSearchFixtures.snapshot(lines: lines, directory: directory)
        return (await SessionContentIndex().search(query: query, in: [snapshot]), snapshot)
    }

    @Test func findsWordFromEarlierReplyThatIsNotInTheTitle() async {
        let (results, snapshot) = await search("zebra")
        #expect(snapshot.title == "Fix the build")
        #expect(results.hits.map(\.sessionId) == [SessionFixtures.firstId])
        #expect(results.hits.first?.location == .conversation(messageIndex: 1, role: .assistant))
    }

    @Test func findsWordFromLaterPromptAndTicketId() async {
        let (ticket, _) = await search("abc-123")
        #expect(ticket.hits.first?.location == .conversation(messageIndex: 2, role: .user))
        let (fileName, _) = await search("Parser.swift")
        #expect(fileName.hits.count == 1)
    }

    @Test func ignoresCaseAndDiacritics() async {
        let (upper, _) = await search("ZEBRA")
        #expect(upper.hits.count == 1)
        let (plain, _) = await search("muller")
        #expect(plain.hits.first?.location == .conversation(messageIndex: 2, role: .user))
        let (accented, _) = await search("MÜLLER")
        #expect(accented.hits.count == 1)
    }

    @Test func requiresEveryWordAcrossTitleAndConversation() async {
        let (both, _) = await search("zebra unicorn")
        #expect(both.hits.count == 1)
        let (missing, _) = await search("zebra giraffe")
        #expect(missing.hits.isEmpty)
        let (mixed, _) = await search("build unicorn")
        #expect(mixed.hits.first?.location == .conversation(messageIndex: 3, role: .assistant))
    }

    @Test func titleOnlyMatchStillAppearsWithoutSnippet() async {
        let (results, _) = await search("build")
        #expect(results.hits.first?.location == .title)
        #expect(results.hits.first?.snippet == nil)
    }

    @Test func toolOutputIsNotSearched() async {
        let lines = [
            SessionFixtures.user("Run it"),
            SessionFixtures.object(["type": "user", "message": ["role": "user", "content": [["type": "tool_result", "content": "secretword"]]]]),
        ]
        let (results, _) = await search("secretword", lines: lines)
        #expect(results.hits.isEmpty)
    }

    @Test func snippetShowsHighlightedMatchesAroundTheFirstHit() async throws {
        let long = String(repeating: "filler words ", count: 30) + "the Zebra parser broke" + String(repeating: " more filler", count: 30)
        let (results, _) = await search("zebra parser", lines: [SessionFixtures.user("Start"), SessionFixtures.assistant(long)])
        let snippet = try #require(results.hits.first?.snippet)
        #expect(snippet.text.hasPrefix("…"))
        #expect(snippet.text.hasSuffix("…"))
        #expect(snippet.text.count < 200)
        #expect(snippet.highlights.map { String(snippet.text[$0]) } == ["Zebra", "parser"])
    }

    @Test func snippetHighlightsEachWord() throws {
        let snippet = SnippetBuilder.snippet(in: "alpha beta\ngamma alpha", words: ["alpha", "gamma"])
        #expect(snippet.text == "alpha beta gamma alpha")
        #expect(snippet.highlights.map { String(snippet.text[$0]) } == ["alpha", "gamma", "alpha"])
    }

    @Test func emptyQueryFindsNothing() async {
        let (results, _) = await search("   ")
        #expect(results.hits.isEmpty)
    }
}
