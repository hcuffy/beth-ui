import Foundation

public struct IpsParser: Sendable {
    static let frameLimit = 12
    static let attributionLimit = 512

    private let sanitizer: CrashSanitizer

    public init(sanitizer: CrashSanitizer = CrashSanitizer()) {
        self.sanitizer = sanitizer
    }

    public func parse(_ data: Data, fallbackDate: Date? = nil) -> CrashSummary? {
        guard let newline = data.firstIndex(of: UInt8(ascii: "\n")) else { return nil }
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(IpsHeader.self, from: data[..<newline]),
            let body = try? decoder.decode(IpsBody.self, from: data[data.index(after: newline)...]),
            let timestamp = header.timestamp.flatMap(date(from:)) ?? fallbackDate
        else { return nil }
        let frames = frames(of: body)
        let shown = frames.prefix(Self.frameLimit)
        let summary = CrashSummary(
            identity: .init(incidentId: header.incidentId, timestamp: timestamp, appVersion: header.appVersion ?? "unknown"),
            failure: .init(
                exceptionType: body.exception.type, signal: body.exception.signal ?? "", termination: body.termination?.text ?? ""),
            trace: .init(frames: shown.map { "\($0.image)  \($0.symbol)" }, attributedFeature: CrashAttribution.feature(for: frames)))
        return sanitizer.summary(summary)
    }

    private func frames(of body: IpsBody) -> [CrashFrame] {
        let faulting = body.faultingThread.flatMap { index in body.threads?.indices.contains(index) == true ? body.threads?[index] : nil }
        let backtrace = body.lastExceptionBacktrace ?? faulting?.frames ?? []
        let images = body.usedImages ?? []
        return backtrace.prefix(Self.attributionLimit).map { frame in
            let image = frame.imageIndex.flatMap { images.indices.contains($0) ? images[$0].name : nil }
            return CrashFrame(image: image ?? "?", symbol: frame.symbol ?? "offset \(frame.imageOffset ?? 0)")
        }
    }

    private func date(from text: String) -> Date? {
        let withoutFraction = text.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        return parsed(text, format: "yyyy-MM-dd HH:mm:ss.SS Z") ?? parsed(withoutFraction, format: "yyyy-MM-dd HH:mm:ss Z")
    }

    private func parsed(_ text: String, format: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter.date(from: text)
    }
}

private struct IpsHeader: Decodable {
    let appVersion: String?
    let timestamp: String?
    let incidentId: String

    enum CodingKeys: String, CodingKey {
        case appVersion = "app_version"
        case timestamp
        case incidentId = "incident_id"
    }
}

private struct IpsBody: Decodable {
    struct Exception: Decodable {
        let type: String
        let signal: String?
    }

    struct Termination: Decodable {
        let namespace: String?
        let indicator: String?
        let code: Int?

        var text: String {
            [namespace, code.map { "code \($0)" }, indicator].compactMap { $0 }.joined(separator: ", ")
        }
    }

    struct Frame: Decodable {
        let imageIndex: Int?
        let imageOffset: Int?
        let symbol: String?
    }

    struct Thread: Decodable {
        let frames: [Frame]?
    }

    struct Image: Decodable {
        let name: String?
    }

    let exception: Exception
    let termination: Termination?
    let faultingThread: Int?
    let threads: [Thread]?
    let usedImages: [Image]?
    let lastExceptionBacktrace: [Frame]?
}
