import AVFoundation
import BethCore

struct MicrophoneHandlers: Sendable {
    let buffer: @Sendable (AVAudioPCMBuffer) -> Void
    let failure: @Sendable (VoiceError) -> Void
}

private final class EngineInput: AudioInputDevice, @unchecked Sendable {
    private var engine: AVAudioEngine?
    private var observer: (any NSObjectProtocol)?
    private let onBuffer: @Sendable (AVAudioPCMBuffer) -> Void
    private let onChange: @Sendable () -> Void

    init(onBuffer: @escaping @Sendable (AVAudioPCMBuffer) -> Void, onChange: @escaping @Sendable () -> Void) {
        self.onBuffer = onBuffer
        self.onChange = onChange
    }

    func install() throws(VoiceError) {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw .noMicrophone }
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [onBuffer] buffer, _ in onBuffer(buffer) }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw .failed("The microphone could not be started.")
        }
        self.engine = engine
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) {
            [onChange] _ in onChange()
        }
    }

    func uninstall() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }
}

final class MicrophoneTap: @unchecked Sendable {
    private var supervisor: AudioInputSupervisor?
    private let queue = DispatchQueue(label: "beth.microphone")

    func start(_ handlers: MicrophoneHandlers) throws(VoiceError) {
        let input = EngineInput(onBuffer: handlers.buffer) { [weak self] in
            self?.queue.async { [weak self] in
                guard let error = self?.supervisor?.rebuild() else { return }
                handlers.failure(error)
            }
        }
        let created = AudioInputSupervisor(device: input)
        queue.sync { supervisor = created }
        try created.start()
    }

    func stop() {
        queue.sync {
            supervisor?.stop()
            supervisor = nil
        }
    }

    static func level(of buffer: AVAudioPCMBuffer) -> Double {
        guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        let samples = UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))
        return AudioLevel.normalized(rms: AudioLevel.rms(of: samples))
    }
}

final class BufferConverter: @unchecked Sendable {
    private let converter: AVAudioConverter?
    private let target: AVAudioFormat

    init(from source: AVAudioFormat, to target: AVAudioFormat) {
        self.target = target
        converter = source == target ? nil : AVAudioConverter(from: source, to: target)
    }

    func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let converter else { return buffer }
        let ratio = target.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 16
        guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return nil }
        var supplied = false
        var failure: NSError?
        let status = converter.convert(to: output, error: &failure) { _, inputStatus in
            if supplied {
                inputStatus.pointee = .noDataNow
                return nil
            }
            supplied = true
            inputStatus.pointee = .haveData
            return buffer
        }
        return status == .error || failure != nil ? nil : output
    }
}
