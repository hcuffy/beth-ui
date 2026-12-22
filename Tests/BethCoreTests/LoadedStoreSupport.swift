@testable import BethCore

extension CustomAccountsStore {
    func loaded() -> CustomAccountsStore {
        load()
        return self
    }
}

extension McpWidgetsStore {
    func loaded() -> McpWidgetsStore {
        load()
        return self
    }
}

extension LocalTasksStore {
    func loaded() -> LocalTasksStore {
        load()
        return self
    }
}

extension InboxStore {
    func loaded() -> InboxStore {
        load()
        return self
    }
}

extension ConnectorCallLog {
    func loaded() -> ConnectorCallLog {
        load()
        return self
    }
}

extension ConnectionStatus {
    func loaded() -> ConnectionStatus {
        refreshTokens()
        return self
    }
}
