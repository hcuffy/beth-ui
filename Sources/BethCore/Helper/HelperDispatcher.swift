import Foundation

@MainActor
public protocol HelperResponder: AnyObject {
    func respond(to command: HelperCommand) async -> HelperResponse
}

public enum HelperDispatcher {
    @MainActor
    public static func handle(_ requestData: Data, responder: any HelperResponder) async -> Data {
        let command: HelperCommand
        do {
            command = try HelperCommand.parse(try HelperCodec.decodeRequest(requestData))
        } catch {
            return HelperCodec.encode(.failure(error.message))
        }
        let response = await responder.respond(to: command)
        let cleaned = HelperResponse(
            ok: response.ok, lines: response.lines?.map(ControlCharacterSanitizer.singleLine),
            error: response.error.map(ControlCharacterSanitizer.singleLine))
        return HelperCodec.encode(cleaned)
    }
}
