import Foundation

struct FocusFetchOutcome {
    var messages: [(SlackDirectChannel, [SlackDirectMessage])]
    var firstFailure: SlackError?
}

private struct FocusFetchResult: Sendable {
    var index: Int
    var channel: SlackDirectChannel
    var outcome: Result<[SlackDirectMessage], SlackError>
}

enum FocusDirectFetcher {
    static func fetch(_ fetches: [FocusChannelFetch], using client: any SlackDirectMessaging) async -> FocusFetchOutcome {
        let results = await withTaskGroup(of: FocusFetchResult.self, returning: [FocusFetchResult].self) { group in
            for (index, fetch) in fetches.enumerated() {
                let channel = fetch.channel
                group.addTask {
                    let outcome: Result<[SlackDirectMessage], SlackError>
                    do throws(SlackError) {
                        outcome = .success(try await client.messages(in: channel.id, since: fetch.since))
                    } catch {
                        outcome = .failure(error)
                    }
                    return FocusFetchResult(index: index, channel: channel, outcome: outcome)
                }
            }
            var collected: [FocusFetchResult] = []
            for await result in group { collected.append(result) }
            return collected
        }
        var fetched: [(SlackDirectChannel, [SlackDirectMessage])] = []
        var firstFailure: SlackError?
        for result in results.sorted(by: { $0.index < $1.index }) {
            switch result.outcome {
            case .success(let messages): fetched.append((result.channel, messages))
            case .failure(let error): firstFailure = firstFailure ?? error
            }
        }
        return FocusFetchOutcome(messages: fetched, firstFailure: firstFailure)
    }
}
