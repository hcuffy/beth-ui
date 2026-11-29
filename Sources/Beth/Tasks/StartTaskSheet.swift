import BethCore
import SwiftUI

struct StartTaskSheet: View {
    let model: StartTaskModel
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            switch model.phase {
            case .loadingOrigins:
                ProgressView("Looking at your repositories")
                    .frame(maxWidth: .infinity, minHeight: 160)
            case .editing, .running:
                StartTaskFormView(model: model)
                    .disabled(model.phase == .running)
            case .finished(let result):
                StartTaskResultView(result: result)
            }
            footer
        }
        .padding(20)
        .frame(width: 640, height: 700)
        .task { await model.load() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Start task")
                .font(.title3.weight(.semibold))
            HStack(spacing: 6) {
                TaskSourceBadge(source: model.item.source)
                Text(verbatim: model.item.identifier)
                    .font(.callout.monospaced())
                Text(verbatim: ControlCharacterSanitizer.singleLine(model.item.title))
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var footer: some View {
        HStack {
            if model.phase == .running {
                ProgressView().controlSize(.small)
                Text("Running steps")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if case .finished = model.phase {
                Button("Done", action: onClose)
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Cancel", role: .cancel, action: onClose)
                    .keyboardShortcut(.cancelAction)
                    .disabled(model.phase == .running)
                Button("Start") {
                    Task { await model.start() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!model.canStart)
            }
        }
    }
}

struct StartTaskResultView: View {
    let result: StartTaskResult

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let refusal = result.refusal {
                Label(refusal, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
            }
            ForEach(result.results) { entry in
                row(entry)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row(_ entry: StartTaskStepResult) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            switch entry.outcome {
            case .succeeded:
                Label(entry.step.title, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .skipped:
                Label("\(entry.step.title): skipped", systemImage: "minus.circle").foregroundStyle(.secondary)
            case .failed(let message):
                Label(entry.step.title, systemImage: "xmark.octagon.fill").foregroundStyle(.red)
                Text(verbatim: ControlCharacterSanitizer.singleLine(message))
                    .font(.callout)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }
        }
    }
}
