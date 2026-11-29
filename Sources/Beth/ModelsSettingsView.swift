import BethCore
import SwiftUI

struct ModelsSettingsView: View {
    let settings: AppSettings

    var body: some View {
        Form {
            ForEach(ModelRole.allCases) { role in
                Section {
                    ModelRoleRow(settings: settings, role: role)
                }
            }
            Section {
                @Bindable var bindableSettings = settings
                Toggle("Enable AI resolve in the conflict resolver", isOn: $bindableSettings.aiResolveEnabled)
            }
            Section {
                Button("Reset to defaults") {
                    settings.resetModelIds()
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct ModelRoleRow: View {
    let settings: AppSettings
    let role: ModelRole
    @State private var isCustom = false
    @State private var draftModelId = ""

    private static let customTag = "custom"

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(selection: selectionBinding) {
                ForEach(ClaudeModel.catalog) { model in
                    Text("\(model.displayName)  ·  \(model.summary)").tag(model.id)
                }
                Divider()
                Text("Custom model ID…").tag(Self.customTag)
            } label: {
                Text(role.roleName).font(.headline)
            }
            .pickerStyle(.menu)
            Text(role.purpose)
                .font(.callout)
                .foregroundStyle(.secondary)
            if let additionalUse = role.additionalUse {
                Text(additionalUse)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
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
        .onAppear { draftModelId = currentModelId }
    }

    private var currentModelId: String {
        settings.modelId(for: role)
    }

    private var showsCustomField: Bool {
        isCustom || ClaudeModel.named(currentModelId) == nil
    }

    private var selectionBinding: Binding<String> {
        Binding {
            showsCustomField ? Self.customTag : currentModelId
        } set: { newValue in
            if newValue == Self.customTag {
                isCustom = true
                draftModelId = currentModelId
            } else {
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
