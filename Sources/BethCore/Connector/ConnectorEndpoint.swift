import Foundation

public enum ConnectorEndpoint {
    public static func message(for text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let message = CustomAccountValidator.urlMessage(trimmed) { return message }
        guard let components = URLComponents(string: trimmed) else { return "Enter a valid URL." }
        guard components.scheme?.lowercased() == "https" else { return "Use https. The connector is reached through your own tunnel." }
        if components.query != nil || components.fragment != nil { return "Remove the query and fragment from the URL." }
        return nil
    }

    public static func endpoint(for text: String) -> String? {
        guard let base = baseUrl(text) else { return nil }
        return base + ConnectorLimits.endpointPath
    }

    public static func origin(for text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard message(for: trimmed) == nil, !trimmed.isEmpty, let components = URLComponents(string: trimmed), let host = components.host else {
            return nil
        }
        let port = components.port.map { ":\($0)" } ?? ""
        return ConnectorOriginPolicy.normalized("https://\(host)\(port)")
    }

    private static func baseUrl(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard message(for: trimmed) == nil, !trimmed.isEmpty else { return nil }
        var base = trimmed
        while base.hasSuffix("/") { base.removeLast() }
        return base
    }
}
