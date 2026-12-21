import BethCore
import SwiftUI

struct CrashReportOnLaunch: ViewModifier {
    @State private var report: CrashReport?

    func body(content: Content) -> some View {
        content
            .task { report = await Self.unseenReport() }
            .sheet(item: $report) { CrashReportSheet(report: $0) }
    }

    @concurrent
    private static func unseenReport() async -> CrashReport? {
        CrashReportSeenStore().takeUnseen(CrashReportReader().reports(since: CrashReportReader.defaultCutoff()))
    }
}
