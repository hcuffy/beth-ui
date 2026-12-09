import AppKit
import BethCore
import SwiftUI

struct GlobalHotkeyRecorderView: View {
    let host: GlobalHotkeyHost

    var body: some View {
        Button(host.isRecording ? "Press keys… (Esc cancels)" : "Record shortcut") {
            host.recordingHint = nil
            host.isRecording.toggle()
        }
        .tooltip("Click, then press the keys you want. Use ⌘, ⌥ or ⌃ with a key. Esc cancels.")
        .background {
            if host.isRecording {
                GlobalHotkeyCaptureView { result in handle(result) }
            }
        }
    }

    private func handle(_ result: GlobalHotkeyRecordingResult) {
        switch result {
        case .accepted(let combination):
            host.stopRecording()
            host.select(combination)
        case .cancelled:
            host.stopRecording()
        case .needsModifier:
            host.recordingHint = "Hold ⌘, ⌥ or ⌃ together with the key."
        case .unsupportedKey:
            host.recordingHint = "That key cannot be used."
        }
    }
}

private struct GlobalHotkeyCaptureView: NSViewRepresentable {
    let onResult: (GlobalHotkeyRecordingResult) -> Void

    func makeNSView(context: Context) -> GlobalHotkeyCaptureNSView {
        let view = GlobalHotkeyCaptureNSView()
        view.onResult = onResult
        return view
    }

    func updateNSView(_ view: GlobalHotkeyCaptureNSView, context: Context) {
        view.onResult = onResult
    }
}

private final class GlobalHotkeyCaptureNSView: NSView {
    var onResult: ((GlobalHotkeyRecordingResult) -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let window else { return }
            window.makeFirstResponder(self)
        }
    }

    override func keyDown(with event: NSEvent) {
        report(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self else { return false }
        report(event)
        return true
    }

    override func resignFirstResponder() -> Bool {
        onResult?(.cancelled)
        return super.resignFirstResponder()
    }

    private func report(_ event: NSEvent) {
        onResult?(GlobalHotkeyRecordingResult(keyCode: UInt32(event.keyCode), eventFlags: event.modifierFlags.rawValue))
    }
}
