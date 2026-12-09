import Foundation

public enum PluginRunError: Error, Equatable {
    case invalidInvocation
    case argumentsTooLong
    case secretInArguments
    case unknownConfigDirectory
    case invalidEnvironment
    case launch(TerminalLaunchError)

    public var message: String {
        switch self {
        case .invalidInvocation: "This command or skill has a name Beth will not run."
        case .argumentsTooLong: "The arguments are longer than \(PluginRun.argumentLimit) characters."
        case .secretInArguments: "The arguments look like they contain a secret. Beth does not send secrets as prompts."
        case .unknownConfigDirectory: "This item belongs to a Claude config folder Beth does not know."
        case .invalidEnvironment: "The Claude config folder is not an existing folder inside your home folder."
        case .launch(let error): error.message
        }
    }
}

public struct PluginRunInput: Sendable, Equatable {
    public let runnable: PluginRunnable
    public let arguments: String
    public let modelId: String?
    public let workingDirectory: String

    public init(runnable: PluginRunnable, arguments: String, modelId: String?, workingDirectory: String) {
        self.runnable = runnable
        self.arguments = arguments
        self.modelId = modelId
        self.workingDirectory = workingDirectory
    }
}

public enum PluginRun {
    public static let argumentLimit = 2000
    public static let allowedEnvironmentKeys: Set<String> = [SessionResume.configEnvironmentName]

    public static func prompt(for runnable: PluginRunnable, arguments: String) throws(PluginRunError) -> String {
        let parts = runnable.invocation.dropFirst().split(separator: ":", omittingEmptySubsequences: false)
        guard runnable.invocation.hasPrefix("/"), (1...2).contains(parts.count), parts.allSatisfy({ PluginNaming.isValidName(String($0)) }) else {
            throw .invalidInvocation
        }
        let cleaned = ControlCharacterSanitizer.singleLine(arguments)
        guard cleaned.count <= argumentLimit else { throw .argumentsTooLong }
        guard !SecretDetector.containsSecretLikeValue(cleaned) else { throw .secretInArguments }
        return cleaned.isEmpty ? runnable.invocation : runnable.invocation + " " + cleaned
    }

    public static func tabRequest(_ input: PluginRunInput, knownConfigs: [ConfigDirectory], homeDirectory: String = NSHomeDirectory())
        throws(PluginRunError) -> TerminalTabRequest
    {
        guard let config = knownConfigs.first(where: { $0.path == input.runnable.configPath }) else { throw .unknownConfigDirectory }
        let prompt = try prompt(for: input.runnable, arguments: input.arguments)
        let command: TerminalLaunchCommand
        do {
            command = try TerminalLaunch.claude(modelId: input.modelId, prompt: prompt)
        } catch {
            throw .launch(error)
        }
        let environment = config.isDefault ? [:] : [SessionResume.configEnvironmentName: config.path]
        try validate(environment: environment, homeDirectory: homeDirectory)
        return TerminalTabRequest(workingDirectory: input.workingDirectory, launchCommand: command, environment: environment)
    }

    public static func validate(environment: [String: String], homeDirectory: String) throws(PluginRunError) {
        let home = URL(fileURLWithPath: homeDirectory).resolvingSymlinksInPath().path
        for (key, value) in environment {
            guard allowedEnvironmentKeys.contains(key) else { throw .invalidEnvironment }
            let resolved = URL(fileURLWithPath: value).resolvingSymlinksInPath().path
            guard resolved.hasPrefix(home + "/"), PluginFileReader.isDirectory(resolved) else { throw .invalidEnvironment }
        }
    }
}
