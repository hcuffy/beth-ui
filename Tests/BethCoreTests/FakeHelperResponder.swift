import BethCore

@MainActor
final class FakeHelperResponder: HelperResponder {
    private(set) var received: [HelperCommand] = []
    var response = HelperResponse.success(["ok"])

    func respond(to command: HelperCommand) async -> HelperResponse {
        received.append(command)
        return response
    }
}
