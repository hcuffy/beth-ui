import BethCore
import SwiftUI

struct ProjectsSettingsSection: View {
    @Bindable var projectsStore: ProjectsStore

    var body: some View {
        Section("Projects") {
            LabeledContent("Folder") {
                HStack {
                    TextField("Folder", text: $projectsStore.folderInput)
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .onSubmit {
                            Task { await projectsStore.submitFolder() }
                        }
                    Button("Choose…") {
                        ProjectFolderPicker.chooseFolder(for: projectsStore)
                    }
                }
            }
            Picker("Look this many folders deep", selection: depthBinding) {
                ForEach(Array(ProjectPreferences.scanDepthRange), id: \.self) { depth in
                    Text("\(depth)").tag(depth)
                }
            }
            .pickerStyle(.segmented)
            .tooltip("1 lists only folders directly inside the projects folder. Higher values also look inside folders that are not repositories.")
            if let message = projectsStore.folderMessage {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
    }

    private var depthBinding: Binding<Int> {
        Binding(
            get: { projectsStore.scanDepth },
            set: { depth in Task { await projectsStore.setScanDepth(depth) } }
        )
    }
}
