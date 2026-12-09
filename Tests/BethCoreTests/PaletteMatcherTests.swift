import Testing

@testable import BethCore

struct PaletteMatcherTests {
    private func item(_ id: String, _ title: String, _ group: PaletteGroup = .action) -> PaletteItem {
        PaletteItem(id: id, title: title, group: group)
    }

    private func ids(_ items: [PaletteItem], _ query: String) -> [String] {
        PaletteMatcher.ranked(items, query: query).map(\.id)
    }

    @Test func bestMatchNeedsAUniqueStrongScore() {
        let sections = [item("inbox", "Go to Inbox", .navigation), item("tasks", "Go to Tasks", .navigation)]
        #expect(PaletteMatcher.bestMatch(sections, query: "go to inbox")?.id == "inbox")
        let starts = [item("a", "Start ABC-31 A", .task), item("b", "Start ABC-327 B", .task)]
        #expect(PaletteMatcher.bestMatch(starts, query: "start abc 3") == nil)
        #expect(PaletteMatcher.bestMatch([item("x", "Reopen window")], query: "rpw") == nil)
    }

    @Test func bestMatchIgnoresAsk() {
        #expect(PaletteMatcher.bestMatch([item("ask", "Ask Claude: hello", .ask)], query: "ask claude") == nil)
    }

    @Test func rankingTiersFollowTheSpecOrder() {
        let items = [
            item("substring", "Reopen window"),
            item("wordPrefix", "Please open window"),
            item("prefix", "Open window now"),
            item("exact", "Open"),
        ]
        #expect(ids(items, "open") == ["exact", "prefix", "wordPrefix", "substring"])
    }

    @Test func subsequenceMatchesTitleOnly() {
        let items = [item("a", "New terminal tab"), item("b", "Refresh")]
        #expect(ids(items, "ntt") == ["a"])
    }

    @Test func everyWordMustMatchTitleSubtitleOrKeywords() {
        var tagged = item("a", "Start task")
        tagged.subtitle = "GitHub"
        tagged.keywords = ["begin"]
        let items = [tagged, item("b", "Start timer")]
        #expect(ids(items, "start github") == ["a"])
        #expect(ids(items, "begin start") == ["a"])
        #expect(ids(items, "start nothing").isEmpty)
    }

    @Test func caseAndDiacriticsAreIgnored() {
        let items = [item("a", "Über Café")]
        #expect(ids(items, "uber cafe") == ["a"])
        #expect(ids(items, "ÜBER") == ["a"])
    }

    @Test func tiesKeepGroupOrderThenTitle() {
        let items = [
            item("project", "Open b", .project), item("action2", "Open z", .action), item("action1", "Open a", .action),
            item("navigation", "Open n", .navigation),
        ]
        #expect(ids(items, "open") == ["navigation", "action1", "action2", "project"])
    }

    @Test func emptyQueryListsNavigationAndActionsFirst() {
        let items = [
            item("task", "Start A", .task), item("action", "New tab", .action), item("agent", "Jump to B", .agent),
            item("navigation", "Go to Agents", .navigation), item("project", "Claude in x", .project),
        ]
        #expect(ids(items, "") == ["action", "navigation", "task", "agent", "project"])
    }

    @Test func resultsAreCappedAtFifty() {
        let items = (0..<120).map { item("i\($0)", "Item \($0)", .task) }
        #expect(PaletteMatcher.ranked(items, query: "").count == 50)
        #expect(PaletteMatcher.ranked(items, query: "item").count == 50)
    }

    @Test func askItemNeedsThreeCharactersAndComesLast() {
        let items = [item("a", "Alpha")]
        #expect(PaletteAsk.item(for: "al") == nil)
        #expect(PaletteAsk.item(for: "a b") == nil)
        #expect(PaletteAsk.item(for: "abc")?.title == "Ask Claude: abc")
        #expect(PaletteAsk.item(for: "abc")?.group == .ask)
        #expect(PaletteMatcher.results(items, query: "zzz").map(\.id) == ["ask"])
        #expect(PaletteMatcher.results(items, query: "alp").map(\.id) == ["a", "ask"])
        #expect(PaletteMatcher.results(items, query: "").map(\.id) == ["a"])
    }

    @Test func askItemFlattensControlCharacters() {
        #expect(PaletteAsk.item(for: "fix\nthe\u{7}bug")?.title == "Ask Claude: fix thebug")
    }

    @Test func askDirectoryPrefersTabThenProjectThenFolderThenHome() {
        let all = AskDirectoryCandidates(
            selectedTabDirectory: "/tab", selectedProjectPath: "/project", projectsFolder: "/folder", homeDirectory: "/home/user")
        #expect(AskDirectory.resolve(all, exists: { _ in true }) == "/tab")
        #expect(AskDirectory.resolve(all, exists: { $0 != "/tab" }) == "/project")
        #expect(AskDirectory.resolve(all, exists: { $0 == "/folder" }) == "/folder")
        #expect(AskDirectory.resolve(all, exists: { _ in false }) == "/home/user")
        var none = all
        none.selectedTabDirectory = nil
        none.selectedProjectPath = ""
        #expect(AskDirectory.resolve(none, exists: { _ in true }) == "/folder")
    }
}
