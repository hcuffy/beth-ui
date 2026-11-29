import Foundation
import Testing

@testable import BethCore

struct McpStreamCollectorTests {
    private func lines(_ messages: [String]) -> Data {
        Data((messages.joined(separator: "\n") + "\n").utf8)
    }

    @Test func notificationsAreCappedButResponsesAreNeverDropped() async {
        let collector = McpStreamCollector()
        let notification = "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/message\",\"params\":{}}"
        let response = "{\"jsonrpc\":\"2.0\",\"id\":7,\"result\":{\"method\":\"inside the result\"}}"
        let flood = Array(repeating: notification, count: McpStreamCollector.notificationCapacity * 3)
        collector.consumeOutput(lines(flood + [response] + flood))
        collector.finishOutput()
        var received: [String] = []
        while let line = await collector.nextLine() { received.append(String(decoding: line, as: UTF8.self)) }
        #expect(received.contains(response))
        #expect(received.filter { $0 == notification }.count == McpStreamCollector.notificationCapacity)
    }

    @Test func consumedNotificationsMakeRoomAgain() async {
        let collector = McpStreamCollector()
        let notification = "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/message\"}"
        for _ in 0..<3 {
            collector.consumeOutput(lines(Array(repeating: notification, count: McpStreamCollector.notificationCapacity)))
            for _ in 0..<McpStreamCollector.notificationCapacity { _ = await collector.nextLine() }
        }
        collector.consumeOutput(lines([notification]))
        collector.finishOutput()
        #expect(await collector.nextLine() != nil)
    }
}
