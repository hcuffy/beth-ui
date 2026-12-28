import BethCore
import CryptoKit
import Foundation
import Testing

@MainActor
struct UpdateStoreHarness {
    let root: URL
    let bundleUrl: URL
    let settings: UpdateSettings
    let store: UpdateStore
    let network: FakeUpdateNetwork
    let backupDirectory: URL

    struct Options {
        var currentVersion = "0.1.0"
        var hasPublicKey = true
        var signsCorrectly = true
        var bundleIdentifierInImage = "example.beth"
        var codesignSucceeds = true
        var channel: UpdateChannel?
        var imageVersion = "0.2.0"
        var supervisor: FeatureSupervisor?
        var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    }

    static func make(_ options: Options = Options()) throws -> UpdateStoreHarness {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("beth-store-\(UUID().uuidString)", isDirectory: true)
        let bundleUrl = root.appendingPathComponent("Applications/Beth.app", isDirectory: true)
        try FileManager.default.createDirectory(at: bundleUrl, withIntermediateDirectories: true)
        try Data("old".utf8).write(to: bundleUrl.appendingPathComponent("marker.txt"))
        let key = Curve25519.Signing.PrivateKey()
        let image = Data("disk image bytes".utf8)
        let signed = options.signsCorrectly ? image : Data("other bytes".utf8)
        let signature = Data(try key.signature(for: signed).base64EncodedString().utf8)
        let listing = UpdateFixtures.listing([UpdateFixtures.release(tag: "v0.2.0"), UpdateFixtures.release(tag: "v0.3.0-beta.1", prerelease: true)])
        let network = FakeUpdateNetwork(listing: listing, signature: signature, image: image)
        let source = UpdateFixtures.source(
            version: options.currentVersion, publicKey: options.hasPublicKey ? key.publicKey.rawRepresentation : nil, bundleUrl: bundleUrl)
        let runner = FakeCommandRunner { request in
            try UpdateStoreHarness.respond(to: request, options: options)
        }
        let suite = "beth.tests.updatestore.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let settings = UpdateSettings(userDefaults: defaults, currentVersion: AppVersion(options.currentVersion))
        if let channel = options.channel { settings.channel = channel }
        var dependencies = UpdateDependencies(
            source: source, network: network, runner: runner, workDirectory: root.appendingPathComponent("updates", isDirectory: true),
            now: { Date(timeIntervalSince1970: 1_800_000_000) })
        dependencies.supervisor = options.supervisor
        dependencies.sleep = options.sleep
        dependencies.verifySignature = { _ in true }
        return UpdateStoreHarness(
            root: root, bundleUrl: bundleUrl, settings: settings, store: UpdateStore(settings: settings, dependencies: dependencies),
            network: network, backupDirectory: root.appendingPathComponent("updates/previous", isDirectory: true))
    }

    var installedMarker: String? {
        (try? Data(contentsOf: bundleUrl.appendingPathComponent("marker.txt"))).map { String(decoding: $0, as: UTF8.self) }
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: root)
    }

    private nonisolated static func respond(to request: CommandRequest, options: Options) throws -> CommandResult {
        switch (request.executable, request.arguments.first) {
        case ("/usr/bin/hdiutil", "attach"):
            guard let mountPoint = request.arguments.last else { return CommandResult(standardOutput: "", exitCode: 1) }
            try makeImageApp(at: URL(fileURLWithPath: mountPoint).appendingPathComponent("Beth.app"), options: options)
            return CommandResult(standardOutput: "")
        case ("/usr/bin/ditto", _):
            try FileManager.default.copyItem(atPath: request.arguments[0], toPath: request.arguments[1])
            return CommandResult(standardOutput: "")
        case ("/usr/bin/codesign", _):
            return CommandResult(
                standardOutput: "", standardError: options.codesignSucceeds ? "" : "invalid signature", exitCode: options.codesignSucceeds ? 0 : 1)
        default:
            return CommandResult(standardOutput: "")
        }
    }

    private nonisolated static func makeImageApp(at url: URL, options: Options) throws {
        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": options.bundleIdentifierInImage, "CFBundleShortVersionString": options.imageVersion]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: contents.appendingPathComponent("Info.plist"))
        try Data("new".utf8).write(to: url.appendingPathComponent("marker.txt"))
    }
}
