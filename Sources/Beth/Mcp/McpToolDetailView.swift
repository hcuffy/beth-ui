import BethCore
import SwiftUI

struct McpToolDetailView: View {
    let services: McpRunnerServices
    let selection: McpToolSelection
    @State private var values: [String: String]
    @State private var formError: String?
    @State private var pending: McpPendingRun?
    @State private var lastArguments: [String: JsonValue]?
    @State private var pinDraft: McpWidget?

    init(services: McpRunnerServices, selection: McpToolSelection) {
        self.services = services
        self.selection = selection
        let defaults = McpToolForm.fields(from: selection.tool.inputSchema).compactMap { field in
            field.defaultText.map { (field.name, $0) }
        }
        _values = State(initialValue: Dictionary(defaults, uniquingKeysWith: { first, _ in first }))
    }

    private var store: McpServersStore { services.store }
    private var fields: [McpFormField] { McpToolForm.fields(from: selection.tool.inputSchema) }
    private var risk: McpToolRisk { McpToolRisk.classify(selection.tool) }
    private var serverId: UUID { selection.account.id }
    private var isRunning: Bool { store.runningServerIds.contains(serverId) }
    private var resultKey: String { McpServersStore.resultKey(serverId: serverId, toolName: selection.tool.name) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                if fields.isEmpty {
                    Text("This tool takes no arguments.")
                        .foregroundStyle(.secondary)
                } else {
                    McpToolFormView(fields: fields, values: $values)
                }
                runRow
                if let outcome = store.lastResults[resultKey] {
                    McpResultView(
                        outcome: outcome,
                        context: McpResultContext(services: services, serverName: selection.account.name, toolName: selection.tool.name))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(ControlCharacterSanitizer.singleLine(selection.tool.name))
        .sheet(item: $pending) { run in
            McpRunConfirmSheet(pending: run, onRun: { confirm(run) }, onCancel: { pending = nil })
        }
        .sheet(item: $pinDraft) { draft in
            McpWidgetSheet(widgets: services.widgets, tool: selection.tool, draft: draft, isNew: true)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: ControlCharacterSanitizer.singleLine(selection.account.name))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(verbatim: ControlCharacterSanitizer.singleLine(selection.tool.name))
                .font(.title2.monospaced())
            McpRiskBadge(risk: risk)
            if let description = selection.tool.description, !description.isEmpty {
                Text(verbatim: ControlCharacterSanitizer.sanitized(description))
                    .textSelection(.enabled)
            }
        }
    }

    private var runRow: some View {
        HStack(spacing: 8) {
            Button("Run") { prepareRun() }
                .keyboardShortcut(.return, modifiers: .command)
                .tooltip(AppShortcut.runMcpTool.tooltip)
                .disabled(isRunning)
            if isRunning { ProgressView().controlSize(.small) }
            pinButton
            if let formError {
                Text(verbatim: formError)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
    }

    @ViewBuilder
    private var pinButton: some View {
        if case .finished(let result)? = store.lastResults[resultKey], !result.isError, let arguments = lastArguments {
            let eligibility = McpWidgetEligibility.evaluate(tool: selection.tool, arguments: arguments)
            let problem = eligibility.helpText ?? services.widgets.storageProblem
            Button("Pin…") {
                pinDraft = McpWidget(
                    serverId: serverId, toolName: selection.tool.name, arguments: arguments,
                    title:
                        "\(ControlCharacterSanitizer.singleLine(selection.account.name)): \(ControlCharacterSanitizer.singleLine(selection.tool.name))"
                )
            }
            .disabled(problem != nil)
            .tooltip(problem ?? "Pin this tool and its arguments as a widget.")
        }
    }

    private func prepareRun() {
        formError = nil
        do {
            let arguments = try McpArgumentBuilder.arguments(fields, values: values)
            let secrets = McpArgumentBuilder.secretLikeFields(fields, values: values)
            let request = McpPendingRun(
                serverName: selection.account.name, toolName: selection.tool.name, arguments: arguments, risk: risk, secretFields: secrets)
            if risk.needsConfirmation || !secrets.isEmpty {
                pending = request
            } else {
                execute(request, authorizedBy: McpRunAuthorization.readOnlyRun)
            }
        } catch {
            formError = error.message
        }
    }

    private func confirm(_ run: McpPendingRun) {
        pending = nil
        execute(run, authorizedBy: McpRunAuthorization.confirmedByUser)
    }

    private func execute(_ run: McpPendingRun, authorizedBy authorize: (McpRunRequest) -> McpRunAuthorization) {
        let request = McpRunRequest(serverId: serverId, toolName: run.toolName, arguments: run.arguments)
        lastArguments = run.arguments
        let authorization = authorize(request)
        Task { _ = await store.run(authorization) }
    }
}
