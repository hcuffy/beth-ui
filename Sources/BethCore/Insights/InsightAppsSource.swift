import Foundation

struct InsightAppsSource: InsightSource {
    let folders: [String]
    let runner: any CommandRunner
    let locateBrew: @Sendable () async -> String?

    func isEnabled(in selection: InsightSourceSelection) -> Bool { selection.apps }

    func collect(context: InsightScanContext) async -> InsightSourceOutput {
        var installed = InsightInstalledTools()
        for folder in folders {
            for name in context.fileSystem.list(directory: folder).allowedNames where name.hasSuffix(".app") {
                installed.appNames.insert(String(name.dropLast(4)).lowercased())
            }
        }
        if let brew = await locateBrew(), !Task.isCancelled {
            installed.formulae = await names(brew: brew, kind: "--formula")
            installed.casks = await names(brew: brew, kind: "--cask")
        }
        return InsightSourceOutput(installedTools: installed)
    }

    private func names(brew: String, kind: String) async -> Set<String> {
        var request = CommandRequest(executable: brew, arguments: ["list", kind, "-1"])
        request.environmentOverrides = ["HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_ANALYTICS": "1"]
        guard let result = try? await runner.run(request), result.exitCode == 0 else { return [] }
        return Set(result.standardOutput.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces).lowercased() })
            .subtracting([""])
    }
}
