import Testing

@testable import BethCore

struct NotificationPermissionPolicyTests {
    @Test func grantedShowsNoNotice() {
        #expect(NotificationPermissionPolicy.notice(for: .granted) == nil)
    }

    @Test func notAskedOffersToAsk() throws {
        let notice = try #require(NotificationPermissionPolicy.notice(for: .notAsked))
        #expect(notice.action == .askForPermission)
        #expect(notice.buttonTitle == "Allow notifications")
    }

    @Test func deniedOffersSystemSettings() throws {
        let notice = try #require(NotificationPermissionPolicy.notice(for: .denied))
        #expect(notice.action == .openSystemSettings)
    }

    @Test func requestsOnlyWhenNotAskedAndNotRequestedBefore() {
        #expect(NotificationPermissionPolicy.shouldRequestBeforeDelivery(state: .notAsked, hasRequested: false))
        #expect(!NotificationPermissionPolicy.shouldRequestBeforeDelivery(state: .notAsked, hasRequested: true))
        #expect(!NotificationPermissionPolicy.shouldRequestBeforeDelivery(state: .denied, hasRequested: false))
        #expect(!NotificationPermissionPolicy.shouldRequestBeforeDelivery(state: .granted, hasRequested: false))
    }
}
