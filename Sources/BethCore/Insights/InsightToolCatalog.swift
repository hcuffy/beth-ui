import Foundation

struct InsightInstalledTools: Equatable, Sendable {
    var appNames: Set<String> = []
    var formulae: Set<String> = []
    var casks: Set<String> = []
}

enum InsightToolCategory: String, Sendable {
    case formatFixups
    case lintFixups
    case recurringFailures
    case repeatedGitStep
}

struct InsightTool: Equatable, Sendable {
    var displayName: String
    var category: InsightToolCategory
    var appBundleName: String?
    var formula: String?
    var cask: String?

    func isInstalled(_ installed: InsightInstalledTools) -> Bool {
        if let appBundleName, installed.appNames.contains(appBundleName.lowercased()) { return true }
        if let formula, installed.formulae.contains(formula.lowercased()) { return true }
        if let cask, installed.casks.contains(cask.lowercased()) { return true }
        return false
    }
}

enum InsightToolCatalog {
    static let tools: [InsightTool] = [
        InsightTool(displayName: "SwiftFormat", category: .formatFixups, formula: "swiftformat"),
        InsightTool(displayName: "SwiftLint", category: .lintFixups, formula: "swiftlint"),
        InsightTool(displayName: "watchexec", category: .recurringFailures, formula: "watchexec"),
        InsightTool(displayName: "pre-commit", category: .repeatedGitStep, formula: "pre-commit"),
    ]

    static func category(forSignalKey key: String) -> InsightToolCategory? {
        switch key {
        case InsightKeys.make("git-fixup", InsightGitFixupGroup.format.rawValue): .formatFixups
        case InsightKeys.make("git-fixup", InsightGitFixupGroup.lint.rawValue): .lintFixups
        case InsightKeys.make("git-fixup", InsightGitFixupGroup.typo.rawValue), InsightKeys.make("git-fixup", InsightGitFixupGroup.fixup.rawValue):
            .repeatedGitStep
        default: key.hasPrefix("failure:") ? .recurringFailures : nil
        }
    }

    static func tool(for category: InsightToolCategory) -> InsightTool? {
        tools.first { $0.category == category }
    }
}
