import AppKit
import BethCore
import Foundation

@MainActor
@Observable
final class VoiceCoordinator {
    static let shared = VoiceCoordinator()

    let session: VoiceSession
    let confirmations = VoiceConfirmationController()
    @ObservationIgnored private let permissions = SystemVoicePermissions()
    @ObservationIgnored private var settings: AppSettings?
    @ObservationIgnored private var monitor: PushToTalkMonitor?
    @ObservationIgnored private var isKeyHeld = false
    @ObservationIgnored private var dismissTask: Task<Void, Never>?
    @ObservationIgnored private let panel = VoiceCapsulePanel()
    @ObservationIgnored private weak var appModel: AppModel?
    @ObservationIgnored var openMainWindow: (() -> Void)?
    @ObservationIgnored private var textTarget: VoiceTextTarget?

    private static let noticeSeconds: Duration = .seconds(5)

    init() {
        session = VoiceSession(permissions: SystemVoicePermissions(), capture: SpeechCaptureRouter(), language: .english)
    }

    var isEnabled: Bool { settings?.voiceEnabled ?? false }

    func configure(settings: AppSettings) {
        self.settings = settings
        panel.actions = actions
        panel.onEscape = { [weak self] in self?.closeCapsule() }
        apply()
        trackPhase()
        trackConfirmation()
    }

    func attach(appModel: AppModel) {
        self.appModel = appModel
    }

    func announce(_ text: String) {
        session.announce(text)
    }

    func apply() {
        guard let settings else { return }
        session.language = settings.preferences.display.voiceLanguage(
            supported: SystemSpeechLocales.identifiers, currentLocale: Locale.current.identifier)
        guard settings.voiceEnabled else {
            monitor?.stop()
            monitor = nil
            confirmations.cancel()
            Task { await session.cancel() }
            return
        }
        if monitor == nil {
            let created = PushToTalkMonitor(key: settings.pushToTalkKey)
            created.onSignal = { [weak self] signal in self?.handle(signal) }
            monitor = created
        }
        monitor?.setKey(settings.pushToTalkKey)
        monitor?.start()
    }

    func toggleFromButton() {
        guard isEnabled else { return }
        if session.phase.isCapturing || isKeyHeld {
            release()
        } else {
            press()
        }
    }

    private func handle(_ signal: PushToTalkSignal) {
        switch signal {
        case .began: press()
        case .ended: release()
        case .tapped: cancelAfterTap()
        }
    }

    private func press() {
        guard isEnabled, !isKeyHeld else { return }
        isKeyHeld = true
        dismissTask?.cancel()
        textTarget = VoiceTextTarget.current()
        Task {
            if await permissions.current().access == .needsPrompt { NSApplication.shared.activate() }
            session.press()
            if !isKeyHeld { session.release() }
        }
    }

    private func release() {
        guard isKeyHeld else { return }
        isKeyHeld = false
        session.release()
    }

    private func cancelAfterTap() {
        isKeyHeld = false
        textTarget = nil
        Task { await session.cancel() }
    }

    private var actions: VoiceCapsuleActions {
        VoiceCapsuleActions(
            confirm: { [weak self] input in self?.confirmations.confirm(input) },
            cancelConfirmation: { [weak self] in self?.confirmations.cancel() },
            close: { [weak self] in self?.closeCapsule() },
            copy: { [weak self] in self?.copyTranscript() },
            finish: { [weak self] in self?.release() },
            installModel: { [weak self] in
                guard let self else { return }
                Task { await self.session.installModel() }
            },
            openSettings: { block in
                guard let url = URL(string: block.kind.settingsUrl) else { return }
                NSWorkspace.shared.open(url)
            })
    }

    private func closeCapsule() {
        isKeyHeld = false
        textTarget = nil
        confirmations.cancel()
        if session.phase.isBusy {
            Task { await session.cancel() }
        } else {
            session.dismiss()
        }
    }

    private func copyTranscript() {
        guard case .review(let text) = session.phase else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        session.dismiss()
    }

    private func handled(_ text: String) -> Bool {
        let target = textTarget
        textTarget = nil
        confirmations.beginUtterance()
        if confirmations.isPending, let control = VoiceGrammar.control(text, language: session.language) {
            session.dismiss()
            confirmations.handle(control)
            return true
        }
        let action = settings?.voiceReleaseAction ?? .dictateOnly
        switch VoiceRelease.route(text, hasTextTarget: target != nil, action: action) {
        case .type(let cleaned):
            guard target?.insert(cleaned) == true else { return false }
            session.dismiss()
            return true
        case .runCommand(let command): return handOver(command)
        case .review: return false
        }
    }

    private func handOver(_ text: String) -> Bool {
        guard let appModel else { return false }
        appModel.pendingVoiceCommand = text
        session.dismiss()
        ActivationPolicy.bringToFront()
        openMainWindow?()
        return true
    }

    private func trackPhase() {
        withObservationTracking {
            _ = session.phase
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.phaseChanged()
                self?.trackPhase()
            }
        }
    }

    private func showPanel() {
        panel.show(session: session, confirmations: confirmations)
    }

    private func trackConfirmation() {
        withObservationTracking {
            _ = confirmations.store.pending
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.confirmationChanged()
                self?.trackConfirmation()
            }
        }
    }

    private func confirmationChanged() {
        if session.phase == .idle, confirmations.card == nil {
            panel.hide()
        } else {
            showPanel()
        }
    }

    private func phaseChanged() {
        dismissTask?.cancel()
        switch session.phase {
        case .idle where confirmations.card == nil:
            panel.hide()
        case .review(let text) where handled(text):
            break
        case .notice:
            showPanel()
            dismissTask = Task { [weak self] in
                try? await Task.sleep(for: Self.noticeSeconds)
                guard !Task.isCancelled else { return }
                self?.session.dismiss()
            }
        default:
            showPanel()
        }
        VoiceAnnouncer.announce(session.phase)
    }
}
