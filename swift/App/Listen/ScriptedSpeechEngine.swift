#if DEBUG
import Foundation
import ListenKit
import SettingsKit

/// Debug builds only: with the `-ListenScriptedSpeech` launch argument, Listen hears a final Chinese line
/// every 0.6 s instead of the microphone, and saves to a scratch folder. UI tests use it to scroll a live
/// transcript on the phone without someone speaking.
actor ScriptedSpeechEngine: SpeechEngine {
    static let launchArgument = "-ListenScriptedSpeech"
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains(launchArgument) }

    private static let lines = ["起初神创造天地。", "地是空虚混沌，渊面黑暗。", "神的灵运行在水面上。", "神说：要有光，就有了光。",
                                "神看光是好的，就把光暗分开了。", "神称光为昼，称暗为夜。"]
    private var continuation: AsyncStream<SpeechEvent>.Continuation?
    private var feeder: Task<Void, Never>?
    private var paused = false

    func capabilities() async -> SpeechCapabilities {
        SpeechCapabilities(supported: true, locales: [.init(locale: .defaultMandarin, name: "Chinese (China mainland)")],
                           microphoneGranted: true)
    }

    func prepare(locale: TranscriptLocale, progress: @escaping @Sendable (Double) -> Void) async throws {}

    func start(locale: TranscriptLocale, recognition: TranscriptRecognitionMode) async throws -> AsyncStream<SpeechEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: SpeechEvent.self, bufferingPolicy: .unbounded)
        self.continuation = continuation
        paused = false
        feeder = Task { [weak self] in
            var index = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(600))
                guard let self, await !self.paused else { continue }
                let line = Self.lines[index % Self.lines.count]
                if let result = SpeechResult(text: line, startMs: index * 2000, endMs: index * 2000 + 1800, isFinal: true) {
                    await self.yield(.result(result))
                }
                index += 1
            }
        }
        return stream
    }

    func pause() async throws { paused = true }
    func resume() async throws { paused = false }
    func stop() async throws { finish() }
    func cancel() async { finish() }

    private func yield(_ event: SpeechEvent) { continuation?.yield(event) }

    private func finish() {
        feeder?.cancel()
        feeder = nil
        continuation?.finish()
        continuation = nil
    }
}
#endif
