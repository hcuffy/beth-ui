import AppKit
import BethCore
import SwiftUI

struct NotificationPermissionNoticeView: View {
    private static let settingsAddress = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"

    @State private var state: NotificationPermissionState?

    var body: some View {
        Group {
            if let state, let notice = NotificationPermissionPolicy.notice(for: state) {
                VStack(alignment: .leading, spacing: 6) {
                    Label(notice.message, systemImage: "bell.slash")
                        .font(.callout)
                        .foregroundStyle(.orange)
                    Button(notice.buttonTitle) { perform(notice.action) }
                        .tooltip(notice.action == .askForPermission ? "Ask macOS to allow notifications" : "Open System Settings")
                }
            }
        }
        .task { await refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await refresh() }
        }
    }

    private func refresh() async {
        state = await NotificationService.shared.permissionState()
    }

    private func perform(_ action: NotificationPermissionAction) {
        switch action {
        case .askForPermission:
            Task {
                _ = await NotificationService.shared.requestAuthorization()
                await refresh()
            }
        case .openSystemSettings:
            guard let url = URL(string: Self.settingsAddress) else { return }
            NSWorkspace.shared.open(url)
        }
    }
}
