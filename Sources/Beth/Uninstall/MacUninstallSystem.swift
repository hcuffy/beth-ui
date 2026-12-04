import BethCore
import Foundation
import ServiceManagement

struct MacUninstallSystem: UninstallSystem {
    let runner: any CommandRunner

    func isLoginItemEnabled() -> Bool {
        SMAppService.mainApp.status == .enabled
    }

    func unregisterLoginItem() throws(UninstallSystemError) {
        do {
            try SMAppService.mainApp.unregister()
        } catch {
            throw .failed(error.localizedDescription)
        }
    }

    func hasSigningCertificate() -> Bool {
        !SigningCertificateKeychain.identities(named: UninstallInventory.signingCertificateName).isEmpty
    }

    func removeSigningCertificate() throws(UninstallSystemError) {
        try SigningCertificateKeychain.remove(named: UninstallInventory.signingCertificateName)
    }

    func resetPrivacyPermissions(bundleIdentifier: String) async throws(UninstallSystemError) {
        let request = CommandRequest(executable: "/usr/bin/tccutil", arguments: ["reset", "All", bundleIdentifier])
        let result: CommandResult
        do {
            result = try await runner.run(request)
        } catch {
            throw .failed(error.localizedDescription)
        }
        guard result.exitCode == 0 else { throw .failed(result.standardError.isEmpty ? "tccutil failed." : result.standardError) }
    }

    func removePreferences(bundleIdentifier: String) {
        UserDefaults.standard.removePersistentDomain(forName: bundleIdentifier)
    }

    func moveToTrash(path: String) throws(UninstallSystemError) {
        do {
            try FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
        } catch {
            throw .failed(error.localizedDescription)
        }
    }
}

extension UninstallModel {
    static func live() -> UninstallModel {
        let bundle = Bundle.main
        let environment = UninstallEnvironment(
            homeDirectory: NSHomeDirectory(), bundleIdentifier: bundle.bundleIdentifier ?? KeychainSecretStore.defaultService,
            applicationPath: bundle.bundleURL.pathExtension == "app" ? bundle.bundleURL.path : nil)
        let discovery = SessionDiscovery()
        let detector = OpenSessionDetector(runner: ProcessCommandRunner(), defaultConfigPath: discovery.defaultConfigPath)
        let dependencies = UninstallDependencies(
            environment: environment, system: MacUninstallSystem(runner: ProcessCommandRunner()),
            hasRunningClaudeSession: { await !(detector.detectProcesses() ?? []).isEmpty })
        return UninstallModel(dependencies: dependencies)
    }
}
