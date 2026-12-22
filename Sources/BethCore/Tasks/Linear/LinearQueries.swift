enum LinearQueries {
    static let viewer = """
        query Viewer { viewer { id name displayName email } }
        """

    static let assignedIssues = """
        query AssignedIssues($filter: IssueFilter, $after: String) {
          viewer {
            assignedIssues(first: 50, after: $after, filter: $filter) {
              nodes {
                identifier
                title
                url
                description
                updatedAt
                state { name type }
                createdAt
                priorityLabel
                labels { nodes { name color } }
                team { key name }
              }
              pageInfo { hasNextPage endCursor }
            }
          }
        }
        """

    static let teamStates = """
        query TeamStates($id: String!) {
          issue(id: $id) {
            id
            team { states { nodes { id name type position } } }
          }
        }
        """

    static let updateState = """
        mutation UpdateState($id: String!, $input: IssueUpdateInput!) {
          issueUpdate(id: $id, input: $input) { success }
        }
        """

    static let unreadNotifications = """
        query UnreadNotifications($first: Int, $after: String) {
          notifications(first: $first, after: $after) {
            nodes {
              ... on IssueNotification {
                id
                type
                readAt
                archivedAt
                snoozedUntilAt
                createdAt
                actor { displayName }
                issue { identifier }
                comment { id }
              }
            }
            pageInfo { hasNextPage endCursor }
          }
        }
        """

    static let markIssueNotificationsRead = """
        mutation MarkIssueNotificationsRead($input: NotificationEntityInput!, $readAt: DateTime!) {
          notificationMarkReadAll(input: $input, readAt: $readAt) { success }
        }
        """

    static let markNotificationRead = """
        mutation MarkNotificationRead($id: String!, $input: NotificationUpdateInput!) {
          notificationUpdate(id: $id, input: $input) { success }
        }
        """

    static var openStatesFilter: [String: Any] { ["state": ["type": ["nin": ["completed", "canceled"]]]] }
}
