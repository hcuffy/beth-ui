import AppKit
import BethCore
import SwiftUI

struct InsightsSettingsView: View {
    @Bindable var settings: InsightsSettings
    let store: InsightStore
    let projectsFolderPath: String
    @State private var isConfirmingTurnOff = false

    private var masterToggle: Binding<Bool> {
        Binding(
            get: { settings.isEnabled },
            set: { newValue in
                if newValue { store.turnOn() } else { isConfirmingTurnOff = true }
            })
    }

    var body: some View {
        Form {
            Section("Productivity insights") {
                Toggle("Productivity insights", isOn: masterToggle)
                Text(
                    "Beth looks at your skills, AI sessions from Claude Code, T3 Code, Cursor and Codex, git history and installed apps on this Mac and suggests changes that could save time. Everything stays on this Mac. Secret files and folders are never opened. Nothing changes until you act."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
            }
            if settings.isEnabled {
                sourcesSection
                scheduleSection
                foldersSection
                InsightsPrivacyGuardSection(settings: settings)
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Turn off and delete insight data?", isPresented: $isConfirmingTurnOff) {
            Button("Turn off and delete", role: .destructive) { store.turnOffAndDeleteData() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Beth stops any scan and deletes all stored insights from this Mac.")
        }
    }

    private var sourcesSection: some View {
        Section("What to look at") {
            Toggle("Skills", isOn: $settings.scansSkills)
            Toggle("AI sessions (Claude Code, T3 Code, Cursor, Codex)", isOn: $settings.scansSessions)
            Toggle("Git history", isOn: $settings.scansGit)
            Toggle("Installed apps", isOn: $settings.scansApps)
        }
    }

    private var scheduleSection: some View {
        Section("Scan schedule") {
            Picker("Scan", selection: $settings.schedule) {
                ForEach(InsightSchedule.allCases) { schedule in Text(schedule.title).tag(schedule) }
            }
        }
    }

    private var foldersSection: some View {
        Section("Scanned folders") {
            if settings.roots.isEmpty {
                Text(
                    "No folders yet. Folders you add scope git history and project skills only. AI sessions (~/.claude, ~/.cursor, ~/.codex, ~/.t3), "
                        + "global skills and apps follow their own switches above, even with no folders."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
            }
            ForEach(settings.roots, id: \.self) { root in
                HStack {
                    Text(verbatim: root)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Remove") { settings.removeRoot(root) }
                }
            }
            HStack {
                Button("Add projects folder") { settings.addRoot(projectsFolderPath) }
                Button("Add folder…", action: chooseFolder)
            }
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            settings.addRoot(url.path)
        }
    }
}
