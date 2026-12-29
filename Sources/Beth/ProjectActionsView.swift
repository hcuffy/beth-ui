import AppKit
import BethCore
import SwiftUI

struct ProjectActionsView: View {
    let repository: GitRepository
    let opener: TerminalOpener
    let modelId: String?

    @Environment(AgentPreferences.self) private var preferences

    @State private var editor: ResolvedApp?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            buttons
            if let message = opener.terminalStore.launchErrorMessage {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
        .task(id: preferences.editorChoice) {
            editor = AppResolver.resolve(preferences.editorChoice, from: KnownApps.editors, using: WorkspaceInstalledApps())
        }
    }

    private var buttons: some View {
        WrappingRow {
            Button("Open terminal here", systemImage: "terminal") {
                opener.open(in: repository.path)
            }
            Button("Open Claude here", systemImage: "sparkles") {
                opener.openClaude(in: repository.path, modelId: modelId)
            }
            .buttonStyle(.borderedProminent)
            Button("Reveal in Finder", systemImage: "folder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: repository.path)])
            }
            if let editor {
                Button("Open in \(editor.name)", systemImage: "chevron.left.forwardslash.chevron.right") {
                    open(in: editor)
                }
            }
            Button("Copy path", systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(repository.path, forType: .string)
            }
        }
        .controlSize(.regular)
    }

    private func open(in editor: ResolvedApp) {
        NSWorkspace.shared.open(
            [URL(fileURLWithPath: repository.path)], withApplicationAt: editor.url, configuration: NSWorkspace.OpenConfiguration())
    }
}
