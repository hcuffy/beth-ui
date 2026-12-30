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
    @ObservationIgnored private(set) var isKeyHeld = false
    @ObservationIgnored private(set) var wasActiveAtPress = false
    @ObservationIgnored private var isPressing = false
    @ObservationIgnored private var isCapsulePrepared = false
    @ObservationIgnored private lazy var presenter = VoiceCapsulePresenter(session: session, confirmations: confirmations.store)
    @ObservationIgnored private let panel = VoiceCapsulePanel()
    @ObservationIgnored private weak var appModel: AppModel?
    @ObservationIgnored var openMainWindow: (() -> Void)?
    @ObservationIgnored var runCommand: ((_ text: String, _ reveal: @escaping @MainActor () -> Void) -> Void)?
    @ObservationIgnored private var textTarget: VoiceTextTarget?

    init() {
        let engines = SpeechCaptureEngines(
            primary: SpeechAnalyzerCapture(), fallback: OnDeviceRecognizerCapture(), primarySupports: SpeechAnalyzerCapture.supports)
        session = VoiceSession(permissions: SystemVoicePermissions(), capture: SpeechCaptureRouter(engines: engines), language: .english)
    }

    var isEnabled: Bool { settings?.voiceEnabled ?? false }

    var isIdle: Bool { !isKeyHeld && !isPressing && session.phase == .idle }

    func configure(settings: AppSettings) {
        self.settings = settings
        prepareCapsule()
        apply()
    }

    func prepareCapsule() {
        guard !isCapsulePrepared else { return }
        isCapsulePrepared = true
        panel.actions = actions
        panel.onEscape = { [weak self] in self?.closeCapsule() }
        panel.onBecomeKey = { [weak self] in self?.confirmations.store.markKeyFocus() }
        presenter.start(surface)
    }

    func attach(appModel: AppModel) {
        self.appModel = appModel
    }

    func selectInbox(_ id: String) {
        appModel?.selectedInboxId = id
    }

    func announce(_ text: String) {
        session.announce(text)
        VoiceControlCoordinator.shared.speakNotice(text)
    }

    func apply() {
        guard let settings else { return }
        session.language = settings.preferences.display.voiceLanguage(
            supported: SystemSpeechLocales.identifiers, currentLocale: Locale.current.identifier)
        VoiceControlCoordinator.shared.mode.useLanguage(session.language)
        guard settings.voiceEnabled else {
            monitor?.stop()
            monitor = nil
            VoiceControlCoordinator.shared.mode.stop()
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
        case .tapped: cancelHold()
        case .cancelled:
            guard isKeyHeld else { return }
            cancelHold()
        }
    }

    private func press() {
        guard isEnabled, !isKeyHeld else { return }
        isKeyHeld = true
        isPressing = true
        wasActiveAtPress = NSApplication.shared.isActive
        VoiceControlCoordinator.shared.speaker.stop()
        confirmations.store.isHandsFree = false
        presenter.cancelAutoDismiss()
        textTarget = VoiceTextTarget.current()
        let generation = session.generation
        Task {
            if await permissions.current().access == .needsPrompt { NSApplication.shared.activate() }
            await VoiceControlCoordinator.shared.mode.yieldMicrophone()
            session.press(ifCurrent: generation)
            if !isKeyHeld { session.release() }
            await session.waitUntilSettled()
            isPressing = false
        }
    }

    private func release() {
        guard isKeyHeld else { return }
        isKeyHeld = false
        session.release()
    }

    private func cancelHold() {
        isKeyHeld = false
        textTarget = nil
        Task { await session.cancel() }
    }

    private var actions: VoiceCapsuleActions {
        VoiceCapsuleActions(
            confirm: { [weak self] input in self?.confirmations.confirm(input) },
            cancelConfirmation: { [weak self] in self?.confirmations.handle(.cancel) },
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
        confirmations.handle(.cancel)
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
        guard let runCommand else { return false }
        session.dismiss()
        Task { [weak self] in
            runCommand(text) {
                ActivationPolicy.bringToFront()
                self?.openMainWindow?()
            }
        }
        return true
    }

    private func showPanel(takesKeyFocus: Bool) {
        panel.show(VoiceCapsuleContent(session: session, confirmations: confirmations, takesKeyFocus: takesKeyFocus))
    }

    private var surface: VoiceCapsulePresenter.Surface {
        var surface = VoiceCapsulePresenter.Surface(
            handleReview: { [weak self] text in self?.handled(text) ?? false },
            show: { [weak self] takesKeyFocus in self?.showPanel(takesKeyFocus: takesKeyFocus) },
            hide: { [weak self] in self?.panel.hide() })
        surface.announce = { VoiceAnnouncer.announce($0) }
        return surface
    }
}
