import AppKit
import BethCore
import Foundation

@MainActor
final class AgentCoordinator {
    let sessionsStore: SessionsStore
    let hooksManager: HooksManager
    let searchModel = SessionSearchModel(searcher: SessionContentIndex())
    let stopFlow: SessionStopFlow
    private let appModel: AppModel
    private let terminalStore: TerminalSessionStore
    private let settings: AppSettings
    private let installedApps = WorkspaceInstalledApps()
    private let speaker = SpokenAlertSpeaker()
    var openMainWindow: (() -> Void)?

    init(sessionsStore: SessionsStore, hooksManager: HooksManager, appModel: AppModel, settings: AppSettings, terminalStore: TerminalSessionStore) {
        self.sessionsStore = sessionsStore
        self.stopFlow = SessionStopFlow(store: sessionsStore)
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
        observeMonitoring()
        sessionsStore.start()
    }

    var preferences: AgentPreferences { settings.preferences.agents }

    var monitoring: SessionMonitoring {
        preferences.monitoring(isHerdrInstalled: sessionsStore.isHerdrInstalled)
    }

    var terminalApp: ResolvedApp? {
        AppResolver.resolve(preferences.terminalChoice, from: KnownApps.terminals, using: installedApps)
    }

    func canJump(_ snapshot: SessionSnapshot) -> Bool {
        JumpContext(hasPane: snapshot.paneId != nil, terminal: terminalApp, isHerdrAvailable: sessionsStore.herdr != nil).canJump
    }

    private func observeMonitoring() {
        let current = withObservationTracking {
            monitoring
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeMonitoring() }
        }
        sessionsStore.apply(current)
    }

    func activate(_ snapshot: SessionSnapshot) {
        if canJump(snapshot) {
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
        let current = sessionsStore.snapshot(id: snapshot.id)
        guard let current, canJump(current), let paneId = current.paneId, let herdr = sessionsStore.herdr, let terminal = terminalApp else { return }
        Task {
            _ = await herdr.focus(paneId: paneId)
            _ = try? await NSWorkspace.shared.openApplication(at: terminal.url, configuration: NSWorkspace.OpenConfiguration())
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

    var replyTargets: [VoiceReplyTarget] {
        sessionsStore.liveSessions.filter { $0.paneId != nil || $0.isPaneAmbiguous }.map {
            VoiceReplyTarget(id: $0.id, names: [$0.title, $0.projectName].filter { !$0.isEmpty })
        }
    }

    func sendReply(_ reply: PendingAgentReply) async -> String? {
        if let refusal = AgentReplyPolicy.refusal(for: reply.message) { return refusal }
        if let refusal = PanePolicy.replyRefusal(for: sessionsStore.snapshot(id: reply.sessionId), paneId: reply.paneId) { return refusal }
        guard let herdr = sessionsStore.herdr else { return "\(PanePolicy.movedMessage) Nothing was sent." }
        return await herdr.prompt(paneId: reply.paneId, text: reply.message) ? nil : "herdr did not accept the text."
    }

    private func notify(_ events: [AttentionEvent]) {
        guard settings.notifyWhenAgentNeedsMe else { return }
        speak(events)
        Task {
            for event in events {
                await NotificationService.shared.postAttention(event)
            }
        }
    }

    private func speak(_ events: [AttentionEvent]) {
        guard SpokenAlert.shouldSpeak(isEnabled: settings.speaksAlerts, quietHours: settings.quietHours, now: Date()),
            settings.alerts.allowsNotifications(from: .agents), !VoiceCoordinator.shared.session.phase.isBusy
        else { return }
        for event in events {
            speaker.speak(SpokenAlert.phrase(for: event), language: .english)
        }
    }

    private func handle(_ response: AgentNotificationResponse) {
        if response.wantsJump || response.paneId != nil, let snapshot = sessionsStore.snapshot(id: response.sessionId), canJump(snapshot) {
            jump(snapshot)
        } else {
            showInBeth(sessionId: response.sessionId)
        }
    }
}
