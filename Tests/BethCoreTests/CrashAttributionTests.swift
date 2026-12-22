import Testing

@testable import BethCore

struct CrashAttributionTests {
    @Test(arguments: [
        ("Beth", "SlackStore.refresh()", FeatureId.slack),
        ("Beth", "closure #1 in closure #2 in SlackClient.send(_:)", .slack),
        ("Beth", "specialized SwiftTerm.Terminal.feed(buffer:)", .terminal),
        ("SwiftTerm", "offset 12", .terminal),
        ("Beth", "InsightT3SessionReader.read()", .insights),
        ("libsqlite3.dylib", "sqlite3_step", .insights),
        ("Beth", "GlobalHotkeyHost.start(openMainWindow:)", .hotkey),
        ("Beth", "static ConnectorSocket.accept()", .connector),
        ("Beth", "partial apply for FileSystemWatcher.handle(_:)", .projects),
        ("Beth", "PathChangeWatcher.fire()", .sessions),
        ("Beth", "TerminalView.draw(_:)", .terminal),
        ("Beth", "TerminalSessionStore.close(_:)", .terminal),
        ("Beth", "TerminalViewRegistry.view(for:)", .terminal),
        ("Beth", "ConnectorServer.accept()", .connector),
        ("Beth", "ConnectorHost.shutdown()", .connector),
    ])
    func mapsFrameToFeature(image: String, symbol: String, feature: FeatureId) {
        #expect(CrashAttribution.feature(for: [CrashFrame(image: image, symbol: symbol)]) == feature)
    }

    @Test func takesTopmostMatchingFrame() {
        let frames = [("libswiftCore.dylib", "abort"), ("Beth", "GlobalHotkeyHost.press()"), ("Beth", "SlackStore.refresh()")]

        #expect(CrashAttribution.feature(for: frames.map { CrashFrame(image: $0.0, symbol: $0.1) }) == .hotkey)
    }

    @Test func ignoresParameterTypesAndUnknownFrames() {
        let frames = [CrashFrame(image: "Beth", symbol: "InboxBuilder.build(_: SlackSnapshot)")]

        #expect(CrashAttribution.feature(for: frames) == nil)
    }
}
