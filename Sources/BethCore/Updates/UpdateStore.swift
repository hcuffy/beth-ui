import Foundation
import Observation

@MainActor
@Observable
public final class UpdateStore {
    public let settings: UpdateSettings
    public let source: UpdateSource
    public private(set) var state: UpdateState = .idle
    public private(set) var dismissedTag: String?
    @ObservationIgnored public var onReleaseFound: (@MainActor (UpdateRelease) -> Void)?

    @ObservationIgnored private let dependencies: UpdateDependencies
    @ObservationIgnored private var stagedApp: StagedUpdate?
    @ObservationIgnored private let supervisor: FeatureSupervisor
    @ObservationIgnored private lazy var poller = SupervisedPoller(
        configuration: PollerConfiguration(
            feature: .updates, interval: Self.checkInterval, initialDelay: Self.firstCheckDelay, sleep: dependencies.sleep),
        supervisor: supervisor
    ) { [weak self] in
        await self?.runScheduledCheck()
    }

    public static let checkInterval: Duration = .seconds(3600)
    public static let firstCheckDelay: Duration = .seconds(15)

    public init(settings: UpdateSettings, dependencies: UpdateDependencies) {
        self.settings = settings
        self.dependencies = dependencies
        source = dependencies.source
        supervisor = dependencies.supervisor ?? .untracked()
        supervisor.markSupervised(.updates)
    }

    public var visibleRelease: UpdateRelease? {
        guard let release = state.release, release.tag != dismissedTag else { return nil }
        return release
    }

    public func startAutomaticChecks() {
        guard !poller.isRunning else { return }
        try? FileManager.default.removeItem(at: stagingDirectory)
        poller.start()
    }

    public func stopAutomaticChecks() {
        poller.stop()
    }

    public func checkForUpdates(isManual: Bool) async {
        guard !state.isBusy else { return }
        if case .ready = state { return }
        guard source.canCheck else {
            if isManual { state = .failed(message: source.unavailableReason ?? "Updates are not set up for this build.", release: nil) }
            return
        }
        if isManual { dismissedTag = nil }
        let previous = state
        state = .checking
        do {
            let release = try await UpdateChecker(source: source, network: dependencies.network).newestRelease(on: settings.channel)
            settings.lastCheckDate = dependencies.now()
            await apply(release, isManual: isManual)
        } catch {
            state = isManual ? .failed(message: error.message, release: nil) : previous
        }
    }

    public func updateNow() async -> Bool {
        switch state {
        case .available(let release), .failed(_, let release?):
            guard await prepare(release) else { return false }
        case .ready:
            break
        case .idle, .checking, .upToDate, .downloading, .installing, .failed(_, nil):
            return false
        }
        return performInstall()
    }

    public func installPendingUpdateOnQuit() {
        guard settings.installsAutomatically, case .ready(let release) = state, settings.channel.includes(release) else { return }
        _ = performInstall()
    }

    public func skipRelease() {
        guard let release = state.release, !state.isBusy else { return }
        settings.skippedVersion = release.tag
        state = .upToDate
    }

    public func dismissBanner() {
        dismissedTag = state.release?.tag
    }

    public func channelChanged() async {
        guard !state.isBusy else { return }
        if case .ready(let release) = state {
            guard !settings.channel.includes(release) else { return }
            stagedApp = nil
            state = .idle
        }
        await checkForUpdates(isManual: true)
    }

    private var backupDirectory: URL {
        dependencies.workDirectory.appendingPathComponent("previous", isDirectory: true)
    }

    private var stagingDirectory: URL {
        dependencies.workDirectory.appendingPathComponent("staging", isDirectory: true)
    }

    private func runScheduledCheck() async {
        guard settings.checksAutomatically, settings.isCheckDue(at: dependencies.now()) else { return }
        await checkForUpdates(isManual: false)
    }

    private func apply(_ release: UpdateRelease?, isManual: Bool) async {
        guard let release, isManual || release.tag != settings.skippedVersion else {
            state = .upToDate
            return
        }
        state = .available(release)
        if !isManual, settings.notifiedVersion != release.tag {
            settings.notifiedVersion = release.tag
            onReleaseFound?(release)
        }
        if !isManual, settings.installsAutomatically, source.canInstall, release.isInstallable {
            _ = await prepare(release)
        }
    }

    private func prepare(_ release: UpdateRelease) async -> Bool {
        state = .downloading(release, progress: 0)
        do {
            try UpdateInstaller.preflight(target: source.bundleUrl, backupDirectory: backupDirectory)
            stagedApp = try await fetchAndStage(release)
            state = .ready(release)
            return true
        } catch {
            state = .failed(message: error.message, release: release)
            return false
        }
    }

    private func performInstall() -> Bool {
        guard case .ready(let release) = state, let staged = stagedApp else { return false }
        state = .installing(release)
        do {
            try UpdateInstaller(verifySignature: dependencies.verifySignature).install(
                staged: staged, over: source.bundleUrl, backupDirectory: backupDirectory)
            stagedApp = nil
            return true
        } catch {
            stagedApp = nil
            state = .failed(message: error.message, release: release)
            return false
        }
    }

    private func reportProgress(_ fraction: Double, tag: String) {
        guard case .downloading(let release, _) = state, release.tag == tag else { return }
        state = .downloading(release, progress: fraction)
    }

    private func fetchAndStage(_ release: UpdateRelease) async throws(UpdateError) -> StagedUpdate {
        guard source.canInstall, let publicKey = source.publicKey, let identifier = source.bundleIdentifier else {
            throw .notAvailable("This build cannot install updates itself. Download the release instead.")
        }
        guard let image = release.diskImage, let signatureAsset = release.signature else { throw .signatureMissing }
        let directory = stagingDirectory
        try? FileManager.default.removeItem(at: directory)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw .stagingFailed("The working folder could not be created.")
        }
        let signature = try await dependencies.network.fetch(signatureAsset.url)
        let imageFile = directory.appendingPathComponent(image.name)
        let tag = release.tag
        try await dependencies.network.download(image.url, to: imageFile) { [weak self] fraction in
            Task { @MainActor in self?.reportProgress(fraction, tag: tag) }
        }
        try UpdateSignatureVerifier.verify(file: imageFile, signature: signature, publicKey: publicKey)
        let staged = try await UpdateStager(runner: dependencies.runner, expectedIdentifier: identifier)
            .stage(diskImage: imageFile, version: release.version, in: directory)
        try? FileManager.default.removeItem(at: imageFile)
        return staged
    }
}
