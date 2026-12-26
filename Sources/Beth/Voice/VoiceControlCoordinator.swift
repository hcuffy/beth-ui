import AppKit
import BethCore
import Observation

@MainActor
@Observable
final class VoiceControlCoordinator {
    static let shared = VoiceControlCoordinator()

    let mode: VoiceControlMode
    @ObservationIgnored var openMainWindow: (() -> Void)?
    private var settings: AppSettings?
    @ObservationIgnored private weak var appModel: AppModel?
    @ObservationIgnored private let hud = VoiceControlHud()
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    private var voice: VoiceCoordinator { VoiceCoordinator.shared }
    private var confirmations: VoiceConfirmationController { voice.confirmations }

    init() {
        let session = VoiceControlSession(
            permissions: SystemVoicePermissions(), capture: SpeechAnalyzerCapture(),
            configuration: VoiceSessionConfiguration(language: .english))
        mode = VoiceControlMode(session: session, environment: VoiceControlEnvironment(supervisor: AppLaunch.supervisor))
    }

    var canToggle: Bool { mode.isOn || (settings != nil && mode.isAvailable) }

    func attach(appModel: AppModel) {
        self.appModel = appModel
    }

    func configure(settings: AppSettings) {
        guard self.settings == nil else { return }
        self.settings = settings
        AppLaunch.supervisor.markSupervised(.voiceControl)
        mode.isEnabledBySettings = { [weak settings] in settings?.voiceEnabled ?? false }
        mode.isPushToTalkIdle = { [weak self] in self?.voice.isIdle ?? true }
        mode.prepare = { [weak self] in self?.prepare() }
        mode.onStop = { [weak self] in self?.dropPending() }
        mode.onUtterance = { [weak self] utterance in self?.route(utterance) }
        hud.onClose = { [weak self] in self?.mode.stop() }
        observeSystem()
        trackState()
        trackConfirmation()
    }

    func showBeth() {
        ActivationPolicy.bringToFront()
        openMainWindow?()
    }

    func finish(_ utterance: VoiceUtterance, matched: String?) {
        mode.noteResult(matched)
        mode.session.finishDeciding(utterance.number, needsConfirmation: confirmations.isPending)
    }

    private func prepare() {
        guard let settings else { return }
        voice.prepareCapsule()
        let language = settings.preferences.display.voiceLanguage(
            supported: SystemSpeechLocales.identifiers, currentLocale: Locale.current.identifier)
        voice.session.language = language
        mode.session.language = language
        mode.idleLimit = settings.preferences.voiceControl.idleLimit
    }

    private func route(_ utterance: VoiceUtterance) {
        confirmations.beginUtterance()
        confirmations.store.isHandsFree = true
        let route = VoiceControlRoute.resolve(utterance.text, language: mode.session.language, surroundings: surroundings)
        switch route {
        case .stop:
            confirmations.handle(.stopListening)
            mode.stop()
        case .showBeth:
            showBeth()
            finish(utterance, matched: "Show Beth")
        case .control(let control): run(control, for: utterance)
        case .command: hand(over: utterance)
        case .ignore(let reason):
            mode.noteUnmatched(reason.message)
            mode.session.finishDeciding(utterance.number, needsConfirmation: confirmations.isPending)
        }
    }

    private func run(_ control: VoiceAction, for utterance: VoiceUtterance) {
        var matched: String?
        if confirmations.isPending, control != .undo {
            confirmations.handle(control)
            matched = control == .confirm ? "Confirm" : "Cancel"
        } else if control == .undo {
            matched = confirmations.undo() ? "Undo" : nil
            if matched == nil { voice.announce("Nothing to undo.") }
        } else if control == .cancel {
            cancelSheets(for: utterance)
            return
        } else {
            voice.announce("Nothing to confirm.")
        }
        finish(utterance, matched: matched)
    }

    private func cancelSheets(for utterance: VoiceUtterance) {
        let isModalOpen = surroundings.isModalOpen
        if closeSheets() {
            finish(utterance, matched: "Cancel")
        } else {
            mode.noteUnmatched(isModalOpen ? "Close this one by hand." : "Nothing to cancel.")
            mode.session.finishDeciding(utterance.number, needsConfirmation: confirmations.isPending)
        }
    }

    private func hand(over utterance: VoiceUtterance) {
        guard let appModel, let openMainWindow else {
            finish(utterance, matched: nil)
            return
        }
        appModel.pendingVoiceControlUtterance = utterance
        if MainWindowReference.window?.isVisible != true { openMainWindow() }
    }

    private func closeSheets() -> Bool {
        guard let appModel else { return false }
        var didClose = appModel.isPaletteVisible || appModel.pendingAgentReply != nil || appModel.mcpSheet != nil
        didClose = didClose || appModel.pluginRun != nil || appModel.pluginAction != nil || appModel.timerRequest != nil
        appModel.isPaletteVisible = false
        appModel.pendingAgentReply = nil
        appModel.mcpSheet = nil
        appModel.pluginRun = nil
        appModel.pluginAction = nil
        appModel.timerRequest = nil
        if appModel.startTaskItem != nil, !appModel.isStartTaskRunning {
            appModel.startTaskItem = nil
            didClose = true
        }
        return didClose
    }

    private var surroundings: VoiceControlSurroundings {
        let application = NSApplication.shared
        let hasSheet = application.windows.contains { $0.attachedSheet != nil }
        var isReplyPending = false
        if case .agentReply = confirmations.store.pending?.subject { isReplyPending = true }
        return VoiceControlSurroundings(
            isAppActive: application.isActive,
            isModalOpen: application.modalWindow != nil || hasSheet || appModel?.isPaletteVisible == true,
            isReplyPending: isReplyPending)
    }

    private func observeSystem() {
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            observe(name, on: workspace)
        }
        observe(Notification.Name("com.apple.screenIsLocked"), on: DistributedNotificationCenter.default())
    }

    private func observe(_ name: Notification.Name, on center: NotificationCenter) {
        observers.append(
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.systemInterrupted() }
            })
    }

    private func systemInterrupted() {
        mode.stop()
        dropPending()
    }

    private func dropPending() {
        appModel?.pendingVoiceControlUtterance = nil
        confirmations.beginUtterance()
        confirmations.handle(.cancel)
    }

    private func trackState() {
        withObservationTracking {
            _ = mode.session.state
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.trackState()
                self?.stateChanged()
            }
        }
    }

    private func stateChanged() {
        if mode.session.state == .off {
            appModel?.pendingVoiceControlUtterance = nil
            hud.hide()
        } else {
            hud.show(mode: mode, confirmations: confirmations)
        }
    }

    private func trackConfirmation() {
        withObservationTracking {
            _ = confirmations.store.pending
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.trackConfirmation()
                guard let self, !self.confirmations.isPending else { return }
                self.mode.session.finishConfirming()
            }
        }
    }
}
