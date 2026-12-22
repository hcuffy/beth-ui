import Foundation
import Testing

@testable import BethCore

struct LinearNotificationPagingTests {
    private static let issues = """
        {"data":{"viewer":{"assignedIssues":{"nodes":[
        {"identifier":"ABC-12","title":"Add export","url":"https://linear.app/example/issue/ABC-12","description":null,
         "updatedAt":"2026-03-01T09:00:00.000Z","state":{"name":"Todo","type":"unstarted"},
         "labels":{"nodes":[]},"team":{"key":"ABC","name":"Example Team"}}]}}}}
        """

    private static func notification(id: String, readAt: String?) -> String {
        let read = readAt.map { #""\#($0)""# } ?? "null"
        return """
            {"id":"\(id)","type":"issueNewComment","readAt":\(read),"archivedAt":null,"snoozedUntilAt":null,
             "createdAt":"2026-03-03T09:00:00.000Z","actor":null,"issue":{"identifier":"ABC-12"},"comment":{"id":"c\(id)"}}
            """
    }

    private static func page(_ rows: [String], next: String?) -> String {
        let info = next.map { #"{"hasNextPage":true,"endCursor":"\#($0)"}"# } ?? #"{"hasNextPage":false,"endCursor":null}"#
        return #"{"data":{"notifications":{"nodes":[\#(rows.joined(separator: ","))],"pageInfo":\#(info)}}}"#
    }

    private static let readPage = page((1...100).map { notification(id: "r\($0)", readAt: "2026-03-04T09:00:00.000Z") }, next: "cursor-1")

    private func client(secondPage: @escaping @Sendable () -> TaskHttpResponse) -> LinearClient {
        let transport = RecordingTaskTransport { request in
            let body = request.httpBody.map { String(decoding: $0, as: UTF8.self) } ?? ""
            guard body.contains("UnreadNotifications") else { return jsonResponse(Self.issues) }
            return body.contains("cursor-1") ? secondPage() : jsonResponse(Self.readPage)
        }
        return LinearClient(token: "test-token", transport: transport, now: { Date(timeIntervalSince1970: 1_800_000_000) })
    }

    @Test func anUnreadCommentBehindAHundredReadNotificationsStillShows() async throws {
        let linear = client { jsonResponse(Self.page([Self.notification(id: "u1", readAt: nil)], next: nil)) }
        let result = try await linear.fetchAssigned()
        let attention = try #require(result.items.first?.attention)
        #expect(attention.notificationIds == ["u1"])
        #expect(!result.notificationsFailed)
    }

    @Test func aFailingSecondPageKeepsTheFirstPage() async throws {
        let linear = client { jsonResponse("{}", status: 500) }
        let result = try await linear.fetchAssigned()
        #expect(result.items.first?.attention == nil)
        #expect(!result.notificationsFailed)
    }
}
