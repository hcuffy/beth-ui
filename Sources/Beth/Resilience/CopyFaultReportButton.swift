import AppKit
import BethCore
import SwiftUI

struct CopyFaultReportButton: View {
    let report: ErrorReport

    var body: some View {
        Button("Copy report") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(report.copyText, forType: .string)
        }
        .tooltip("Copy what happened, to paste into a bug report")
    }
}
