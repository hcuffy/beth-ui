import Foundation

public enum AIResolveError: Error, Equatable {
    case invalidResponse
    case noUsableResolutions
    case modelFailure(String)
    case invalidModel
    case executableNotFound
    case timedOut
    case launchFailed(String)

    public var message: String {
        switch self {
        case .invalidResponse: "The answer was not valid JSON. Nothing was applied."
        case .noUsableResolutions: "The answer contained no usable resolutions. Nothing was applied."
        case .modelFailure(let detail): "Claude Code reported an error: \(detail)"
        case .invalidModel: "The coding model ID in Settings is not valid."
        case .executableNotFound: "Claude Code was not found. Install it and sign in first."
        case .timedOut: "Claude did not answer within 120 seconds."
        case .launchFailed(let detail): detail
        }
    }
}

public enum AIResolveParser {
    public static func parse(_ output: String, validIndexes: Set<Int>) throws(AIResolveError) -> [AIProposal] {
        let text = try responseText(from: output)
        guard let object = firstObject(in: text, containing: "resolutions"), let entries = object["resolutions"] as? [[String: Any]] else {
            throw .invalidResponse
        }
        var seen = Set<Int>()
        var proposals: [AIProposal] = []
        for entry in entries {
            guard let index = (entry["index"] as? Int) ?? (entry["index"] as? Double).map(Int.init), validIndexes.contains(index),
                !seen.contains(index), let replacement = entry["text"] as? String
            else { continue }
            seen.insert(index)
            let explanation = (entry["explanation"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            proposals.append(AIProposal(chunkIndex: index, text: replacement, explanation: explanation))
        }
        guard !proposals.isEmpty else { throw .noUsableResolutions }
        return proposals.sorted { $0.chunkIndex < $1.chunkIndex }
    }

    private static func responseText(from output: String) throws(AIResolveError) -> String {
        guard let envelope = (try? JSONSerialization.jsonObject(with: Data(output.utf8))) as? [String: Any], envelope["resolutions"] == nil else {
            return output
        }
        if envelope["is_error"] as? Bool == true {
            throw .modelFailure((envelope["result"] as? String) ?? "unknown error")
        }
        guard let result = envelope["result"] as? String else { throw .invalidResponse }
        return result
    }

    private static func firstObject(in text: String, containing key: String) -> [String: Any]? {
        let characters = Array(text.utf8)
        var start = 0
        while start < characters.count {
            guard characters[start] == UInt8(ascii: "{"), let end = matchingBrace(in: characters, from: start) else {
                start += 1
                continue
            }
            let candidate = Data(characters[start...end])
            if let object = (try? JSONSerialization.jsonObject(with: candidate)) as? [String: Any], object[key] != nil {
                return object
            }
            start += 1
        }
        return nil
    }

    private static func matchingBrace(in bytes: [UInt8], from start: Int) -> Int? {
        var depth = 0
        var isInString = false
        var isEscaped = false
        for index in start..<bytes.count {
            let byte = bytes[index]
            if isInString {
                if isEscaped {
                    isEscaped = false
                } else if byte == UInt8(ascii: "\\") {
                    isEscaped = true
                } else if byte == UInt8(ascii: "\"") {
                    isInString = false
                }
                continue
            }
            switch byte {
            case UInt8(ascii: "\""): isInString = true
            case UInt8(ascii: "{"): depth += 1
            case UInt8(ascii: "}"):
                depth -= 1
                if depth == 0 { return index }
            default: break
            }
        }
        return nil
    }
}
