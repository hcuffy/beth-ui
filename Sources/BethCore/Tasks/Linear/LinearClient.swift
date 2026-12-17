import Foundation

public struct LinearClient: TaskNotificationClient {
    public static let endpoint = "https://api.linear.app/graphql"
    private static let bodyLimit = 4000

    public let source = TaskSource.linear

    private let token: String
    private let transport: any TaskHttpTransport
    let now: @Sendable () -> Date

    public init(
        token: String, transport: any TaskHttpTransport = HardenedTaskHttpTransport(), now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.token = token
        self.transport = transport
        self.now = now
    }

    public func currentAccount() async throws(TaskClientError) -> TaskAccount {
        let data: LinearViewerData = try await execute(query: LinearQueries.viewer, variables: [:])
        let viewer = data.viewer
        let name = viewer.name ?? viewer.displayName ?? ""
        let login = viewer.displayName ?? viewer.name ?? ""
        return TaskAccount(login: login, displayName: name)
    }

    public func assignedItems() async throws(TaskClientError) -> [WorkItem] {
        try await fetchAssigned().items
    }

    public func fetchAssigned() async throws(TaskClientError) -> TaskFetchResult {
        let paged = try await TaskPaging.collect(from: String?.none) { (after) throws(TaskClientError) in
            var variables: [String: Any] = ["filter": LinearQueries.openStatesFilter]
            if let after { variables["after"] = after }
            let data: LinearIssuesData = try await execute(query: LinearQueries.assignedIssues, variables: variables)
            let connection = data.viewer.assignedIssues
            let items = try connection.nodes.map { (node) throws(TaskClientError) in try Self.item(from: node) }
            return PageOutcome(items: items, next: connection.nextCursor.map { Optional($0) })
        }
        var items = CodeHostJson.deduplicated(paged.items)
        let unread = try? await unreadAttention()
        let attention = unread ?? [:]
        for index in items.indices { items[index].attention = attention[items[index].identifier] }
        var result = TaskFetchResult(items: items, isTruncated: paged.isTruncated, partialFailure: paged.failure)
        result.notificationsFailed = unread == nil
        return result
    }

    public func moveToStarted(identifier: String, stateName: String = "") async throws(TaskClientError) {
        let states: LinearStatesData = try await execute(query: LinearQueries.teamStates, variables: ["id": identifier])
        guard let issue = states.issue else { throw .remote(message: "The issue was not found.") }
        let target = try Self.targetState(in: issue.team.states.nodes, named: stateName)
        let variables: [String: Any] = ["id": issue.id, "input": ["stateId": target.id]]
        let result: LinearUpdateData = try await execute(query: LinearQueries.updateState, variables: variables)
        guard result.issueUpdate.success else { throw .remote(message: "Linear did not move the issue.") }
    }

    private static func targetState(in states: [LinearWorkflowState], named name: String) throws(TaskClientError) -> LinearWorkflowState {
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !wanted.isEmpty {
            guard let match = states.first(where: { $0.name.caseInsensitiveCompare(wanted) == .orderedSame }) else {
                let available = states.sorted { $0.position < $1.position }.map(\.name).joined(separator: ", ")
                throw .remote(
                    message: "This team has no state named \"\(wanted)\". Available states: \(available). Fix the name in Settings → Start task.")
            }
            return match
        }
        let started = states.filter { $0.type == "started" }.sorted { $0.position < $1.position }
        guard let first = started.first else { throw .remote(message: "The team has no started state.") }
        return first
    }

    private static func item(from node: LinearIssueNode) throws(TaskClientError) -> WorkItem {
        guard let url = URL(string: node.url), url.scheme?.lowercased() == "https" else { throw .decoding(message: "invalid issue URL") }
        var item = WorkItem(source: .linear, kind: .issue, identifier: node.identifier, title: node.title, url: url)
        item.projectPath = node.team?.key
        item.state = node.state?.name ?? ""
        item.labels = node.labels?.nodes.map(\.name) ?? []
        item.labelColors = LabelHex.dictionary((node.labels?.nodes ?? []).map { ($0.name, $0.color) })
        item.priority = node.priorityLabel == "No priority" ? nil : node.priorityLabel
        item.createdAt = node.createdAt.flatMap(TMetricTimerParser.parseDate) ?? .distantPast
        item.body = String((node.description ?? "").prefix(bodyLimit))
        item.updatedAt = node.updatedAt.flatMap(TMetricTimerParser.parseDate) ?? .distantPast
        return item
    }

    func execute<Payload: Decodable>(query: String, variables: [String: Any]) async throws(TaskClientError) -> Payload {
        guard !token.isEmpty else { throw .missingToken }
        guard let url = URL(string: Self.endpoint) else { throw .invalidBaseUrl }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])
        } catch {
            throw .transport(message: error.localizedDescription)
        }
        let response = try await transport.send(request)
        if response.status == 400, let errors = Self.errors(in: response.body), !errors.isEmpty { throw Self.failure(for: errors) }
        try TaskHttpStatus.check(response)
        let envelope: LinearEnvelope<Payload>
        do {
            envelope = try JSONDecoder().decode(LinearEnvelope<Payload>.self, from: response.body)
        } catch {
            throw .decoding(message: error.localizedDescription)
        }
        if let errors = envelope.errors, !errors.isEmpty { throw Self.failure(for: errors) }
        guard let data = envelope.data else { throw .decoding(message: "missing data") }
        return data
    }

    private static func errors(in body: Data) -> [LinearGraphQLError]? {
        try? JSONDecoder().decode(LinearEnvelope<LinearIgnoredData>.self, from: body).errors
    }

    private static func failure(for errors: [LinearGraphQLError]) -> TaskClientError {
        if errors.contains(where: \.isAuthentication) { return .unauthorized }
        if errors.contains(where: \.isRateLimit) { return .rateLimited }
        return .remote(message: errors.map(\.message).joined(separator: "; "))
    }
}

private struct LinearIgnoredData: Decodable {}
