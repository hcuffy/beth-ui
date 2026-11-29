import AppKit
import BethCore
import SwiftUI

struct ProjectActionsView: View {
    let repository: GitRepository
    let opener: TerminalOpener
    let advisorModelId: String

    private static let cursorApplicationPath = "/Applications/Cursor.app"

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            buttons
            if let message = opener.terminalStore.launchErrorMessage {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
    }

    private var buttons: some View {
        HStack {
            Button("Open terminal here", systemImage: "terminal") {
                opener.open(in: repository.path)
            }
            Button("Open Claude here", systemImage: "sparkles") {
                opener.openClaude(in: repository.path, modelId: advisorModelId)
            }
            .buttonStyle(.borderedProminent)
            Button("Reveal in Finder", systemImage: "folder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: repository.path)])
            }
            if FileManager.default.fileExists(atPath: Self.cursorApplicationPath) {
                Button("Open in Cursor", systemImage: "chevron.left.forwardslash.chevron.right") {
                    openInCursor()
                }
            }
            Button("Copy path", systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(repository.path, forType: .string)
            }
        }
        .controlSize(.regular)
    }

    private func openInCursor() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", "Cursor", repository.path]
        try? process.run()
    }
}
