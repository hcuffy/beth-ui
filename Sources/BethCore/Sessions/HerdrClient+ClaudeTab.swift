import Foundation

public struct HerdrClaudeTab: Sendable, Equatable {
    public var directory: String
    public var label: String
    public var modelId: String?
    public var prompt: String
    public var promptDirectory: String

    public init(directory: String, label: String, modelId: String?, prompt: String, promptDirectory: String) {
        self.directory = directory
        self.label = label
        self.modelId = modelId
        self.prompt = prompt
        self.promptDirectory = promptDirectory
    }
}

public enum HerdrTabError: Error, Equatable, Sendable {
    case invalid(String)
    case failed(String)

    public var message: String {
        switch self {
        case .invalid(let text), .failed(let text): text
        }
    }
}

public enum HerdrClaudeCommand {
    public static func singleQuoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    public static func text(modelId: String?, promptFile: String) -> String {
        let file = singleQuoted(promptFile)
        let model = modelId.map { "--model \(singleQuoted($0)) " } ?? ""
        return "claude \(model)-- \"$(cat \(file) && rm -f \(file))\""
    }

    public static func paneId(fromTabCreated output: String) -> String? {
        guard let root = (try? JSONSerialization.jsonObject(with: Data(output.utf8))) as? [String: Any],
            let result = root["result"] as? [String: Any], let pane = result["root_pane"] as? [String: Any],
            let paneId = pane["pane_id"] as? String, HerdrClient.isValidPaneId(paneId)
        else { return nil }
        return paneId
    }
}

extension HerdrClient {
    @discardableResult
    public func openClaudeTab(_ tab: HerdrClaudeTab, fileManager: FileManager = .default) async throws(HerdrTabError) -> String {
        guard ClaudeModel.modelArguments(for: tab.modelId) != nil else {
            throw .invalid(TerminalLaunchError.invalidModelId(tab.modelId ?? "").message)
        }
        guard !tab.prompt.isEmpty, !tab.prompt.unicodeScalars.contains(where: { $0.value == 0 }) else {
            throw .invalid(TerminalLaunchError.invalidPrompt.message)
        }
        guard tab.directory.hasPrefix("/") else { throw .invalid("The folder for the herdr tab is not an absolute path.") }
        let file = try Self.writePrompt(tab, fileManager: fileManager)
        do throws(HerdrTabError) {
            let created = try await runHerdr(["tab", "create", "--cwd", tab.directory, "--label", String(tab.label.prefix(60)), "--focus"])
            guard let paneId = HerdrClaudeCommand.paneId(fromTabCreated: created) else {
                throw HerdrTabError.failed("herdr did not report the new pane.")
            }
            _ = try await runHerdr(["pane", "run", paneId, HerdrClaudeCommand.text(modelId: tab.modelId, promptFile: file)])
            return paneId
        } catch {
            try? fileManager.removeItem(atPath: file)
            throw error
        }
    }

    private func runHerdr(_ arguments: [String]) async throws(HerdrTabError) -> String {
        let result: CommandResult
        do {
            result = try await runner.run(CommandRequest(executable: executable, arguments: arguments))
        } catch {
            throw .failed("herdr could not be started.")
        }
        guard result.exitCode == 0 else { throw .failed("herdr exited with \(result.exitCode). Is herdr running?") }
        return result.standardOutput
    }

    private static func writePrompt(_ tab: HerdrClaudeTab, fileManager: FileManager) throws(HerdrTabError) -> String {
        let file = (tab.promptDirectory as NSString).appendingPathComponent(UUID().uuidString + ".txt")
        do {
            try fileManager.createDirectory(
                atPath: tab.promptDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            guard fileManager.createFile(atPath: file, contents: Data(tab.prompt.utf8), attributes: [.posixPermissions: 0o600]) else {
                throw HerdrTabError.failed("The prompt file could not be written.")
            }
        } catch let error as HerdrTabError {
            throw error
        } catch {
            throw .failed("The prompt file could not be written.")
        }
        return file
    }
}
