import AppKit
import BethCore
import SwiftUI

struct SafeModeBanner: View {
    @Environment(StartupSequence.self) private var startup
    @Environment(FeatureSupervisor.self) private var supervisor

    var body: some View {
        if startup.needsBanner {
            VStack(alignment: .leading, spacing: 8) {
                if startup.context.didResetFail { resetFailure }
                if !startup.pausedFeatures.isEmpty { pausedNotice }
            }
            .controlSize(.small)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.orange.opacity(0.12))
            .accessibilityElement(children: .contain)
        }
    }

    private var resetFailure: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Your settings were not reset. Beth could not save a copy of them first, so it kept them.")
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("OK") { startup.dismissResetFailure() }
                .tooltip("Hide this message")
        }
    }

    @ViewBuilder
    private var pausedNotice: some View {
        let paused = startup.pausedFeatures
        Label(startup.context.headline(paused: paused), systemImage: "exclamationmark.shield")
            .fixedSize(horizontal: false, vertical: true)
        if startup.context.suggestsReset { resetSuggestion }
        HStack(spacing: 8) {
            Button("Resume all") { Task { await supervisor.resumeAll() } }
                .tooltip("Start everything that is paused")
            Button("Copy report") { copyReport(paused: paused) }
                .tooltip("Copy what happened, to paste into a bug report")
            if !startup.context.suggestsReset {
                Button("Reset settings…", action: SettingsResetPrompt.run)
                    .tooltip("Save a copy of your settings, then start with the default ones")
            }
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: 4) {
            ForEach(paused, id: \.self) { feature in
                Button("Resume \(feature.title)") { Task { await supervisor.resume(feature) } }
                    .buttonStyle(.link)
                    .tooltip("Start \(feature.title) again now")
            }
        }
    }

    private var resetSuggestion: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Beth keeps quitting while it starts. Resetting your settings may help. A copy is saved first.")
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            Button("Reset settings…", action: SettingsResetPrompt.run)
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .tint(.red)
                .tooltip("Save a copy of your settings, then start with the default ones")
        }
    }

    private func copyReport(paused: [FeatureId]) {
        let report = startup.context.report(
            paused: paused,
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
    }
}
