import Foundation

public struct UpdateStager: Sendable {
    public static let appName = "Beth.app"

    private let runner: any CommandRunner
    private let expectedIdentifier: String

    public init(runner: any CommandRunner, expectedIdentifier: String) {
        self.runner = runner
        self.expectedIdentifier = expectedIdentifier
    }

    public func stage(diskImage: URL, version: AppVersion, in directory: URL) async throws(UpdateError) -> URL {
        let mountPoint = directory.appendingPathComponent("mount", isDirectory: true)
        let staged = directory.appendingPathComponent(Self.appName, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)
        } catch {
            throw .stagingFailed("The working folder could not be created.")
        }
        try await run(
            "/usr/bin/hdiutil", ["attach", diskImage.path, "-nobrowse", "-readonly", "-noverify", "-noautoopen", "-mountpoint", mountPoint.path])
        let result = await copyAndCheck(mountPoint: mountPoint, staged: staged, version: version)
        _ = try? await runner.run(CommandRequest(executable: "/usr/bin/hdiutil", arguments: ["detach", mountPoint.path, "-quiet"]))
        try? FileManager.default.removeItem(at: mountPoint)
        switch result {
        case .success: return staged
        case .failure(let error): throw error
        }
    }

    private func copyAndCheck(mountPoint: URL, staged: URL, version: AppVersion) async -> Result<Void, UpdateError> {
        let original = mountPoint.appendingPathComponent(Self.appName, isDirectory: true)
        let attributes = try? FileManager.default.attributesOfItem(atPath: original.path)
        guard let type = attributes?[.type] as? FileAttributeType, type == .typeDirectory else {
            return .failure(.wrongApp("The disk image has no \(Self.appName)."))
        }
        try? FileManager.default.removeItem(at: staged)
        do {
            try await run("/usr/bin/ditto", [original.path, staged.path])
            try await run("/usr/bin/codesign", ["--verify", "--strict", "--deep", staged.path])
            try check(app: staged, version: version)
            return .success(())
        } catch {
            try? FileManager.default.removeItem(at: staged)
            return .failure(error)
        }
    }

    private func check(app: URL, version: AppVersion) throws(UpdateError) {
        let infoUrl = app.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: infoUrl),
            let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { throw .wrongApp("Its Info.plist cannot be read.") }
        guard info["CFBundleIdentifier"] as? String == expectedIdentifier else { throw .wrongApp("It has another bundle identifier.") }
        guard UpdateSource.version(in: info) == version else {
            throw .wrongApp("Its version is not \(version).")
        }
    }

    private func run(_ executable: String, _ arguments: [String]) async throws(UpdateError) {
        do {
            let result = try await runner.run(CommandRequest(executable: executable, arguments: arguments))
            guard result.exitCode == 0 else {
                let detail = result.standardError.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200)
                throw UpdateError.stagingFailed(detail.isEmpty ? "A step failed." : String(detail))
            }
        } catch let error as UpdateError {
            throw error
        } catch {
            throw .stagingFailed("A step could not start.")
        }
    }
}
