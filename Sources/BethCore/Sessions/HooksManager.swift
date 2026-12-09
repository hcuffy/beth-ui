import Foundation
import Observation

public struct HooksEntry: Identifiable, Sendable, Equatable {
    public let config: ConfigDirectory
    public let state: HookInstallState

    public var id: String { config.id }
}

@MainActor
@Observable
public final class HooksManager {
    public private(set) var entries: [HooksEntry] = []
    public var errorMessage: String?

    @ObservationIgnored private let installer: HooksInstaller
    @ObservationIgnored private let paths: BethSupportPaths

    public init(installer: HooksInstaller, paths: BethSupportPaths) {
        self.installer = installer
        self.paths = paths
    }

    public var hookScriptPath: String { paths.hookScript }

    public func refresh(configs: [ConfigDirectory]) {
        entries = configs.filter { !$0.isReadOnly }.map { HooksEntry(config: $0, state: installer.state(of: $0)) }
    }

    public func preview(_ action: HookAction, for config: ConfigDirectory) -> HooksPreview? {
        do {
            try HookScript.install(at: paths)
            errorMessage = nil
            return try installer.preview(action, for: config)
        } catch let error as HooksInstallerError {
            errorMessage = error.message
        } catch {
            errorMessage = "Could not prepare the hook script."
        }
        return nil
    }

    public func apply(_ preview: HooksPreview) {
        do {
            try installer.apply(preview)
            errorMessage = nil
        } catch {
            errorMessage = error.message
        }
        refresh(configs: entries.map(\.config))
    }
}
