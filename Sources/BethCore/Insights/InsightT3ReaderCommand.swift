import Foundation

public enum InsightT3ReaderCommand {
    public static let name = "insights-t3-read"

    public static func run(arguments: [String]) -> HelperCLIResult {
        let request: InsightT3ReadRequest
        do {
            request = try InsightT3ReadRequest(commandArguments: arguments)
        } catch {
            return failure(error.message)
        }
        let result = InsightT3SessionReader().read(request)
        guard let output = InsightT3WireResult(result: result).encoded() else { return failure("Could not encode the result.") }
        return HelperCLIResult(standardOutput: [output], standardError: [], exitCode: HelperCLIResult.success)
    }

    private static func failure(_ message: String) -> HelperCLIResult {
        HelperCLIResult(standardOutput: [], standardError: [message], exitCode: HelperCLIResult.failure)
    }
}
