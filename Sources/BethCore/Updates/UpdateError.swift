import Foundation

public enum UpdateError: Error, Equatable, Sendable {
    case notAvailable(String)
    case network(String)
    case rateLimited
    case badResponse(String)
    case tooLarge
    case signatureMissing
    case signatureInvalid
    case stagingFailed(String)
    case wrongApp(String)
    case notWritable(String)
    case installFailed(String)

    public var message: String {
        switch self {
        case .notAvailable(let reason): reason
        case .network(let detail): "Could not reach the update server. \(detail)"
        case .rateLimited: "GitHub is limiting requests from this network. Try again later."
        case .badResponse(let detail): "The update server sent an answer Beth does not understand. \(detail)"
        case .tooLarge: "The update is larger than Beth allows, so it was not used."
        case .signatureMissing: "This release has no signature, so Beth will not install it."
        case .signatureInvalid: "The signature of the download does not match. Beth did not install it."
        case .stagingFailed(let detail): "Beth could not unpack the update. \(detail)"
        case .wrongApp(let detail): "The download is not the expected Beth. \(detail)"
        case .notWritable(let detail): "Beth cannot replace itself here. \(detail)"
        case .installFailed(let detail): "The update could not be installed. \(detail)"
        }
    }
}
