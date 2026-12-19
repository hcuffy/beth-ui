import Foundation
import Testing

@testable import BethCore

struct SlackScopeHeaderTests {
    private func response(_ headers: [String: String]) -> TaskHttpResponse {
        TaskHttpResponse(status: 200, headers: headers, body: Data())
    }

    @Test func missingHeaderMeansUnknown() {
        #expect(SlackClient.scopes(in: response([:])) == nil)
    }

    @Test func emptyHeaderMeansUnknown() {
        #expect(SlackClient.scopes(in: response(["x-oauth-scopes": ""])) == nil)
        #expect(SlackClient.scopes(in: response(["x-oauth-scopes": " , "])) == nil)
    }

    @Test func headerWithTheSendScopeIsParsed() {
        let scopes = SlackClient.scopes(in: response(["x-oauth-scopes": "im:history, chat:write,im:read"]))
        #expect(scopes == ["im:history", "chat:write", "im:read"])
        #expect(scopes?.contains(FocusStore.sendScope) == true)
    }

    @Test func headerWithoutTheSendScopeIsKnownAndLacksIt() {
        let scopes = SlackClient.scopes(in: response(["x-oauth-scopes": "im:history,im:read"]))
        #expect(scopes?.contains(FocusStore.sendScope) == false)
    }
}
