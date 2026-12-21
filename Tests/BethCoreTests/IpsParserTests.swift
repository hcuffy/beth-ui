import Foundation
import Testing

@testable import BethCore

struct IpsParserTests {
    private let parser = IpsParser(sanitizer: CrashSanitizer(homeDirectory: CrashReportFixtures.homeDirectory))

    @Test func readsHeaderAndFailure() throws {
        let summary = try #require(parser.parse(CrashReportFixtures.data()))

        #expect(summary.incidentId == "11111111-2222-3333-4444-555555555555")
        #expect(summary.appVersion == "1.2.3")
        #expect(summary.timestamp == Date(timeIntervalSince1970: 1_797_771_802))
        #expect(summary.exceptionType == "EXC_CRASH")
        #expect(summary.signal == "SIGABRT")
        #expect(summary.termination == "SIGNAL, code 6, Abort trap: 6")
    }

    @Test func resolvesFaultingThreadFramesWithImageNames() throws {
        let summary = try #require(parser.parse(CrashReportFixtures.data()))

        #expect(summary.frames == ["libswiftCore.dylib  SlackStore.refresh()", "Beth  Caller.step1()"])
        #expect(summary.attributedFeature == .slack)
    }

    @Test func keepsTwelveFrames() throws {
        let summary = try #require(parser.parse(CrashReportFixtures.data(.init(frameCount: 30))))

        #expect(summary.frames.count == 12)
    }

    @Test func prefersLastExceptionBacktrace() throws {
        let text = String(decoding: CrashReportFixtures.data(), as: UTF8.self)
            .replacingOccurrences(
                of: #""faultingThread": 1,"#,
                with: #""faultingThread": 1, "lastExceptionBacktrace": [{"imageIndex": 0, "symbol": "Thrower.fail()"}],"#)

        #expect(try #require(parser.parse(Data(text.utf8))).frames == ["Beth  Thrower.fail()"])
    }

    @Test(arguments: ["", "not json", "{}\n{}", "{\"timestamp\":\"x\",\"incident_id\":\"a\"}\n{\"exception\":{\"type\":\"EXC\"}}"])
    func rejectsMalformedInput(_ text: String) {
        #expect(parser.parse(Data(text.utf8)) == nil)
    }
}
