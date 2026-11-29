import AppKit
import BethCore
import Carbon.HIToolbox
import Observation

private let hotkeySignature: OSType = 0x4245_5448
private let hotkeyNumber: UInt32 = 1

private func globalHotkeyHandler(_ call: EventHandlerCallRef?, _ event: EventRef?, _ context: UnsafeMutableRawPointer?) -> OSStatus {
    var identifier = EventHotKeyID()
    let status = GetEventParameter(
        event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil,
        &identifier)
    guard let context, status == noErr, identifier.signature == hotkeySignature, identifier.id == hotkeyNumber else {
        return OSStatus(eventNotHandledErr)
    }
    let host = Unmanaged<GlobalHotkeyHost>.fromOpaque(context).takeUnretainedValue()
    MainActor.assumeIsolated { host.pressed() }
    return noErr
}

@MainActor
@Observable
final class GlobalHotkeyHost {
    let settings: GlobalHotkeySettings
    private(set) var state = GlobalHotkeyState.off

    @ObservationIgnored private var registration: EventHotKeyRef?
    @ObservationIgnored private var handler: EventHandlerRef?
    @ObservationIgnored private var openMainWindow: (@MainActor () -> Void)?

    init(settings: GlobalHotkeySettings) {
        self.settings = settings
    }

    func start(openMainWindow: @escaping @MainActor () -> Void) {
        self.openMainWindow = openMainWindow
        apply()
    }

    func apply() {
        unregister()
        guard settings.isEnabled else { return }
        let choice = settings.choice
        guard !choice.isTaken(by: Self.systemShortcuts()) else {
            state = .taken
            return
        }
        installHandlerIfNeeded()
        let identifier = EventHotKeyID(signature: hotkeySignature, id: hotkeyNumber)
        let status = RegisterEventHotKey(
            choice.keyCode, choice.modifiers, identifier, GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &registration)
        state = status == noErr ? .registered : .taken
    }

    func pressed() {
        if NSApplication.shared.isActive, let window = MainWindowReference.window, window.isVisible, window.isKeyWindow {
            NSApplication.shared.hide(nil)
            return
        }
        openMainWindow?()
        ActivationPolicy.bringToFront()
        MainWindowReference.window?.makeKeyAndOrderFront(nil)
    }

    private func installHandlerIfNeeded() {
        guard handler == nil else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(), globalHotkeyHandler, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    private func unregister() {
        if let registration { UnregisterEventHotKey(registration) }
        registration = nil
        state = .off
    }

    private static func systemShortcuts() -> [SystemShortcut] {
        var array: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&array) == noErr, let entries = array?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return entries.compactMap { entry in
            guard let code = entry[kHISymbolicHotKeyCode as String] as? Int, let modifiers = entry[kHISymbolicHotKeyModifiers as String] as? Int
            else { return nil }
            let isEnabled = entry[kHISymbolicHotKeyEnabled as String] as? Bool ?? true
            return SystemShortcut(keyCode: UInt32(truncatingIfNeeded: code), modifiers: UInt32(truncatingIfNeeded: modifiers), isEnabled: isEnabled)
        }
    }
}
