import BethCore
import SwiftUI

struct ModelsSettingsView: View {
    let settings: AppSettings

    var body: some View {
        Form {
            Section {
                Text(
                    "Beth does not pick a model. Claude Code uses the model from your own Claude Code settings and plan. Choose a model below only to override it."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
            }
            ForEach(ModelRole.allCases) { role in
                Section {
                    ModelRoleRow(settings: settings, role: role)
                }
            }
            AiFeaturesSection(settings: settings)
            Section {
                Button("Use the Claude Code default for all") {
                    settings.resetModelIds()
                }
                .tooltip("Removes every model override. Beth then starts Claude without a model option.")
            }
        }
        .formStyle(.grouped)
    }
}

struct AiFeaturesSection: View {
    @Bindable var settings: AppSettings

    var body: some View {
        @Bindable var tasks = settings.tasks
        Section {
            Toggle("AI resolve in the conflict resolver", isOn: $settings.aiResolveEnabled)
            Toggle("Ask Claude tab on tasks", isOn: $tasks.isAssistantEnabled)
        } header: {
            Text("AI features")
        } footer: {
            Text("Both are off by default. Each use shows what is sent to the model and waits for your confirmation.")
        }
    }
}

struct ModelRoleRow: View {
    let settings: AppSettings
    let role: ModelRole
    @State private var isCustom = false
    @State private var draftModelId = ""

    private static let customTag = "custom"
    private static let defaultTag = "default"

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(selection: selectionBinding) {
                Text(ClaudeModel.defaultLabel).tag(Self.defaultTag)
                Divider()
                ForEach(ClaudeModel.catalog) { model in
                    Text("\(model.displayName)  ·  \(model.summary)").tag(model.id)
                }
                Divider()
                Text("Custom model ID…").tag(Self.customTag)
            } label: {
                Text(role.roleName).font(.headline)
            }
            .pickerStyle(.menu)
            .tooltip("Claude Code default starts Claude without a model option.")
            Text(role.purpose)
                .font(.callout)
                .foregroundStyle(.secondary)
            if showsCustomField {
                TextField("Model ID", text: draftBinding)
                    .textFieldStyle(.roundedBorder)
                    .font(.body.monospaced())
                    .overlay {
                        if isDraftInvalid {
                            RoundedRectangle(cornerRadius: 6).stroke(.red, lineWidth: 1)
                        }
                    }
                if isDraftInvalid {
                    Label(
                        "Use letters, digits and . _ : [ ] - only, not starting with -. This ID is not saved.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.callout)
                    .foregroundStyle(.red)
                }
            }
        }
        .onAppear { draftModelId = currentModelId ?? "" }
    }

    private var currentModelId: String? {
        settings.modelId(for: role)
    }

    private var showsCustomField: Bool {
        guard !isCustom else { return true }
        guard let currentModelId else { return false }
        return ClaudeModel.named(currentModelId) == nil
    }

    private var selectionBinding: Binding<String> {
        Binding {
            if showsCustomField { return Self.customTag }
            return currentModelId ?? Self.defaultTag
        } set: { newValue in
            switch newValue {
            case Self.customTag:
                isCustom = true
                draftModelId = currentModelId ?? ""
            case Self.defaultTag:
                isCustom = false
                settings.setModelId(nil, for: role)
            default:
                isCustom = false
                settings.setModelId(newValue, for: role)
            }
        }
    }

    private var isDraftInvalid: Bool {
        !ClaudeModel.isValidIdentifier(draftModelId)
    }

    private var draftBinding: Binding<String> {
        Binding {
            draftModelId
        } set: { newValue in
            draftModelId = newValue
            settings.setModelId(newValue, for: role)
        }
    }
}
