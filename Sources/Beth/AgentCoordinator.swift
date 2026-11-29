import AppKit
import BethCore
import Foundation

@MainActor
final class AgentCoordinator {
    static let ghosttyBundleIdentifier = "com.mitchellh.ghostty"

    let sessionsStore: SessionsStore
    let hooksManager: HooksManager
    private let appModel: AppModel
    private let terminalStore: TerminalSessionStore
    private let settings: AppSettings
    var openMainWindow: (() -> Void)?

    init(sessionsStore: SessionsStore, hooksManager: HooksManager, appModel: AppModel, settings: AppSettings, terminalStore: TerminalSessionStore) {
        self.sessionsStore = sessionsStore
        self.hooksManager = hooksManager
        self.appModel = appModel
        self.settings = settings
        self.terminalStore = terminalStore
    }

    func start() {
        sessionsStore.onAttention = { [weak self] events in
            self?.notify(events)
        }
        let delegate = NotificationService.shared.delegate
        delegate.setAgentResponseHandler { [weak self] response in
            self?.handle(response)
        }
        NotificationService.shared.registerCategories()
        sessionsStore.start()
    }

    func activate(_ snapshot: SessionSnapshot) {
        if snapshot.paneId != nil {
            jump(snapshot)
        } else {
            showInBeth(sessionId: snapshot.id)
        }
    }

    func showInBeth(sessionId: String) {
        appModel.selection = .agents
        appModel.selectedSessionId = sessionId
        openMainWindow?()
        ActivationPolicy.bringToFront()
    }

    func jump(_ snapshot: SessionSnapshot) {
        guard let paneId = snapshot.paneId, let herdr = sessionsStore.herdr else { return }
        Task {
            _ = await herdr.focus(paneId: paneId)
            NSRunningApplication.runningApplications(withBundleIdentifier: Self.ghosttyBundleIdentifier).first?.activate()
        }
    }

    func resume(_ snapshot: SessionSnapshot, isFork: Bool) {
        let request = SessionResumeRequest(session: snapshot.session, knownConfigs: sessionsStore.configs, isFork: isFork)
        do {
            let tab = try SessionResume.tabRequest(request)
            terminalStore.launchErrorMessage = nil
            openMainWindow?()
            ActivationPolicy.bringToFront()
            terminalStore.openTab(tab)
        } catch {
            terminalStore.launchErrorMessage = error.message
        }
    }

    private func notify(_ events: [AttentionEvent]) {
        guard settings.notifyWhenAgentNeedsMe else { return }
        Task {
            for event in events {
                await NotificationService.shared.postAttention(event)
            }
        }
    }

    private func handle(_ response: AgentNotificationResponse) {
        if response.wantsJump || response.paneId != nil, let snapshot = sessionsStore.snapshot(id: response.sessionId), snapshot.paneId != nil {
            jump(snapshot)
        } else {
            showInBeth(sessionId: response.sessionId)
        }
    }
}
