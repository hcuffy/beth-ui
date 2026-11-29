import BethCore
import SwiftUI

struct PluginRunSheet: View {
    let services: PluginsServices
    let runnable: PluginRunnable
    @State private var arguments = ""
    @State private var directory: String
    @State private var errorMessage: String?
    @Environment(\.dismiss) private var dismiss

    init(services: PluginsServices, runnable: PluginRunnable) {
        self.services = services
        self.runnable = runnable
        _directory = State(initialValue: services.defaultDirectory)
    }

    private var input: PluginRunInput {
        PluginRunInput(runnable: runnable, arguments: arguments, modelId: services.modelId, workingDirectory: directory)
    }

    private var promptResult: Result<String, PluginRunError> {
        Result { () throws(PluginRunError) -> String in try PluginRun.prompt(for: runnable, arguments: arguments) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Run \(ControlCharacterSanitizer.singleLine(runnable.invocation))")
                .font(.title3.weight(.semibold))
            if !runnable.description.isEmpty {
                Text(verbatim: runnable.description)
                    .foregroundStyle(.secondary)
            }
            if !runnable.argumentHint.isEmpty {
                TextField("Arguments", text: $arguments, prompt: Text(verbatim: runnable.argumentHint))
                    .onSubmit(run)
            }
            Picker("Folder", selection: $directory) {
                ForEach(services.directoryChoices, id: \.self) { path in
                    Text(verbatim: (path as NSString).lastPathComponent).tag(path)
                }
            }
            Text("Claude config folder: \(services.configLabel(for: runnable.configPath))")
                .font(.callout)
                .foregroundStyle(.secondary)
            preview
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Run", action: run)
                    .keyboardShortcut(.defaultAction)
                    .disabled(isInvalid)
            }
        }
        .padding(20)
        .frame(width: 480)
    }

    private var isInvalid: Bool {
        if case .failure = promptResult { true } else { false }
    }

    @ViewBuilder
    private var preview: some View {
        Text("Claude gets exactly this text:")
            .font(.subheadline.weight(.medium))
        switch promptResult {
        case .success(let prompt):
            Text(verbatim: prompt)
                .font(.callout.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 6))
        case .failure(let error):
            Label(error.message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
        if let errorMessage {
            Label(errorMessage, systemImage: "xmark.octagon.fill")
                .foregroundStyle(.red)
        }
    }

    private func run() {
        guard !isInvalid else { return }
        if let message = services.run(input) {
            errorMessage = message
        } else {
            dismiss()
        }
    }
}
