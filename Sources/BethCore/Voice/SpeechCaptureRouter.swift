public struct SpeechCaptureEngines: Sendable {
    let primary: any SpeechCapturing
    let fallback: any SpeechCapturing
    let primarySupports: @Sendable (SpeechLanguage) async -> Bool

    public init(
        primary: any SpeechCapturing, fallback: any SpeechCapturing,
        primarySupports: @escaping @Sendable (SpeechLanguage) async -> Bool
    ) {
        self.primary = primary
        self.fallback = fallback
        self.primarySupports = primarySupports
    }
}

public actor SpeechCaptureRouter: SpeechCapturing {
    private let engines: SpeechCaptureEngines
    private var current: (any SpeechCapturing)?
    private var generation = 0

    public init(engines: SpeechCaptureEngines) {
        self.engines = engines
    }

    public func start(language: SpeechLanguage) async throws(VoiceError) -> AsyncStream<VoiceCaptureEvent> {
        generation += 1
        let started = generation
        await stopCurrent()
        guard started == generation else { return Self.finishedEvents() }
        do {
            let events = try await engines.primary.start(language: language)
            return await adopt(engines.primary, events: events, generation: started)
        } catch {
            guard error == .languageUnsupported(language) || error == .onDeviceUnavailable(language) else { throw error }
        }
        guard started == generation else { return Self.finishedEvents() }
        let events = try await engines.fallback.start(language: language)
        return await adopt(engines.fallback, events: events, generation: started)
    }

    public func stop() async {
        generation += 1
        await stopCurrent()
    }

    public func installModel(for language: SpeechLanguage) async throws(VoiceError) {
        if await engines.primarySupports(language) {
            try await engines.primary.installModel(for: language)
        } else {
            try await engines.fallback.installModel(for: language)
        }
    }

    private func adopt(_ engine: any SpeechCapturing, events: AsyncStream<VoiceCaptureEvent>, generation started: Int) async
        -> AsyncStream<VoiceCaptureEvent>
    {
        guard started == generation else {
            await engine.stop()
            return Self.finishedEvents()
        }
        current = engine
        return events
    }

    private func stopCurrent() async {
        guard let active = current else { return }
        current = nil
        await active.stop()
    }

    private static func finishedEvents() -> AsyncStream<VoiceCaptureEvent> {
        AsyncStream { $0.finish() }
    }
}
