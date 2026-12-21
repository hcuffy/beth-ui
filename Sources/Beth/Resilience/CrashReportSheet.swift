import AppKit
import BethCore
import SwiftUI

struct CrashReportSheet: View {
    let report: CrashReport
    @Environment(\.dismiss) private var dismiss

    private var summary: CrashSummary { report.summary }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Beth crashed").font(.title2).bold()
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 6) {
                row("Version", value: summary.appVersion)
                row("Time", value: summary.timestamp.formatted(date: .abbreviated, time: .standard))
                row("Feature", value: summary.attributedFeature?.title ?? "Unknown")
                row("Exception", value: "\(summary.exceptionType) \(summary.signal)")
                row("Termination", value: summary.termination)
            }
            ScrollView([.horizontal, .vertical]) {
                Text(summary.frames.joined(separator: "\n"))
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .frame(height: 200)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
            Text("The report stays on this Mac.").font(.caption).foregroundStyle(.secondary)
            HStack {
                CopyCrashReportButton(summary: summary)
                Button("Open in Console") { openInConsole() }
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 560)
    }

    private func row(_ label: String, value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(value).textSelection(.enabled)
        }
    }

    private func openInConsole() {
        let workspace = NSWorkspace.shared
        guard let console = workspace.urlForApplication(withBundleIdentifier: "com.apple.Console") else {
            workspace.activateFileViewerSelecting([report.fileURL])
            return
        }
        workspace.open([report.fileURL], withApplicationAt: console, configuration: NSWorkspace.OpenConfiguration())
    }
}

struct CopyCrashReportButton: View {
    let summary: CrashSummary

    var body: some View {
        Button("Copy report") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(summary.copyText, forType: .string)
        }
    }
}
