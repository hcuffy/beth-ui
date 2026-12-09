import Foundation
import Observation

public struct McpImportReport: Equatable, Sendable {
    public var imported: [ImportedMcpServer] = []
    public var failures: [String] = []

    public init() {}
}

public struct McpDiscoveryGroup: Equatable, Sendable {
    public var label: String
    public var servers: [DiscoveredMcpServer]
}

public struct McpDiscoveryDependencies {
    public var homeDirectory: String
    public var projectFolders: @MainActor () -> [String]
    public var userDefaults: UserDefaults

    public init(
        homeDirectory: String = NSHomeDirectory(), projectFolders: @escaping @MainActor () -> [String] = { [] },
        userDefaults: UserDefaults = .standard
    ) {
        self.homeDirectory = homeDirectory
        self.projectFolders = projectFolders
        self.userDefaults = userDefaults
    }
}

@MainActor
@Observable
public final class McpDiscoveryStore {
    public static let scannedKey = "mcpDiscoveryScanned"
    public static let offerAnsweredKey = "mcpDiscoveryOfferAnswered"
    public static let bannerCountKey = "mcpDiscoveryBannerCount"
    public static let bannerDismissedKey = "mcpDiscoveryBannerDismissed"

    public private(set) var servers: [DiscoveredMcpServer] = []
    public private(set) var isScanning = false
    public private(set) var hidesAddedServers = false
    public private(set) var bannerCount: Int
    public private(set) var isOfferingScan = false
    public var selection: Set<String> = []

    @ObservationIgnored private let accounts: CustomAccountsStore
    @ObservationIgnored private let dependencies: McpDiscoveryDependencies

    public init(accounts: CustomAccountsStore, dependencies: McpDiscoveryDependencies = McpDiscoveryDependencies()) {
        self.accounts = accounts
        self.dependencies = dependencies
        let isDismissed = dependencies.userDefaults.bool(forKey: Self.bannerDismissedKey)
        bannerCount = isDismissed ? 0 : dependencies.userDefaults.integer(forKey: Self.bannerCountKey)
    }

    public var visibleServers: [DiscoveredMcpServer] {
        hidesAddedServers ? servers.filter { !$0.isAlreadyAdded } : servers
    }

    public func groups(prioritizing integration: Integration?) -> [McpDiscoveryGroup] {
        var order: [String] = []
        var members: [String: [DiscoveredMcpServer]] = [:]
        for server in visibleServers {
            let label = server.primarySource?.label ?? "Other"
            if members[label] == nil { order.append(label) }
            members[label, default: []].append(server)
        }
        let groups = order.map { label in
            let sorted = (members[label] ?? []).enumerated().sorted { left, right in
                let leftFirst = Self.isPrioritized(left.element, integration), rightFirst = Self.isPrioritized(right.element, integration)
                return leftFirst == rightFirst ? left.offset < right.offset : leftFirst
            }
            return McpDiscoveryGroup(label: label, servers: sorted.map(\.element))
        }
        return groups.enumerated().sorted { left, right in
            let leftFirst = left.element.servers.contains { Self.isPrioritized($0, integration) }
            let rightFirst = right.element.servers.contains { Self.isPrioritized($0, integration) }
            return leftFirst == rightFirst ? left.offset < right.offset : leftFirst
        }.map(\.element)
    }

    public static func isPrioritized(_ server: DiscoveredMcpServer, _ integration: Integration?) -> Bool {
        guard let integration else { return false }
        return McpKnownIntegrations.integration(for: server) == integration
    }

    public func selectAll() {
        selection = Set(visibleServers.filter { !$0.isAlreadyAdded }.map(\.id))
    }

    public func nameHasClash(_ server: DiscoveredMcpServer) -> Bool {
        servers.contains { $0.id != server.id && $0.name.lowercased() == server.name.lowercased() }
    }

    public func scan(hidingAdded: Bool = false) async {
        guard !isScanning else { return }
        isScanning = true
        hidesAddedServers = hidingAdded
        let discovery = McpDiscovery(homeDirectory: dependencies.homeDirectory, projectFolders: dependencies.projectFolders())
        let found = await Task.detached { discovery.scan() }.value
        servers = McpDiscovery.markAlreadyAdded(found, existing: accounts.accounts)
        selection = selection.intersection(Set(servers.filter { !$0.isAlreadyAdded }.map(\.id)))
        isScanning = false
    }

    public func offerFirstLaunchScanIfNeeded() {
        let defaults = dependencies.userDefaults
        guard !defaults.bool(forKey: Self.scannedKey), !defaults.bool(forKey: Self.offerAnsweredKey) else { return }
        guard accounts.loadError == nil, accounts.mcpServers.isEmpty else {
            defaults.set(true, forKey: Self.scannedKey)
            return
        }
        isOfferingScan = true
    }

    public func declineScanOffer() {
        dependencies.userDefaults.set(true, forKey: Self.offerAnsweredKey)
        isOfferingScan = false
    }

    public func acceptScanOffer() async {
        dependencies.userDefaults.set(true, forKey: Self.offerAnsweredKey)
        dependencies.userDefaults.set(true, forKey: Self.scannedKey)
        isOfferingScan = false
        await scan()
        let count = servers.filter { !$0.isAlreadyAdded }.count
        guard count > 0 else { return }
        dependencies.userDefaults.set(count, forKey: Self.bannerCountKey)
        bannerCount = count
    }

    public func dismissBanner() {
        dependencies.userDefaults.set(true, forKey: Self.bannerDismissedKey)
        bannerCount = 0
    }

    public func importSelected() -> McpImportReport {
        var report = McpImportReport()
        var taken = Set(accounts.accounts.map(\.name))
        for server in servers where selection.contains(server.id) && !server.isAlreadyAdded {
            let id = UUID()
            let name = DiscoveredMcpServer.uniqueName(for: server, taken: taken)
            guard let submission = server.makeSubmission(id: id, name: name) else {
                report.failures.append("\(server.name) has a name or value Beth cannot store.")
                continue
            }
            do {
                try accounts.save(submission)
                taken.insert(name)
                report.imported.append(ImportedMcpServer(server: server, accountId: id, accountName: name))
            } catch {
                report.failures.append("\(server.name) could not be saved (\(error)).")
            }
        }
        servers = McpDiscovery.markAlreadyAdded(servers, existing: accounts.accounts)
        selection = []
        if !report.imported.isEmpty { dismissBanner() }
        return report
    }
}
