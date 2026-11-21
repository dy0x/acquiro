import AVFoundation
import CoreMedia
import Foundation
import ListenKit
import Speech
import Synchronization

/// Listen's `SpeechEngine` over Apple's on-device recognizer: `SpeechTranscriber` and
/// `SpeechAnalyzer` for recognition, `AssetInventory` for the Mandarin model, `AVAudioEngine` for
/// the microphone. A port of the Flutter plugin's `LiveTranscriptionService`
/// (`ios/Runner/TranscriptionPlugin.swift`) without its state machine, which is `ListenSession`'s
/// now. The contract it keeps is written on `SpeechEngine`; this file only notes where it does so.
///
/// Nothing here can run on the Mac or a simulator. Whether speech is heard at all is a device check.
///
/// ## Threads
///
/// The engine is an actor. Audio arrives on Core Audio's real-time thread through the input tap,
/// which only copies the buffer into a bounded queue; a detached task converts it to the analyzer's
/// format and feeds a second bounded queue; another reads recognizer results and yields them into
/// the session's unbounded event stream. Either queue overflowing ends the recording with
/// `audioGap` instead of losing speech silently, as in Flutter (128 buffers each).
///
/// ## One recording, one `Capture`
///
/// Everything a recording owns (the audio engine, analyzer, queues, tasks, observers and its hold
/// on the audio session) is in one `Capture`. A `stop` or `cancel` that is still unwinding touches
/// only its own capture, so it cannot silence the next recording. The capture's hold on the audio
/// session is released once, by whichever ends it first.
actor AppleSpeechEngine: SpeechEngine {
    private let audio: AudioSessionCoordinator
    private var reserved: Locale?
    private var prepared: Prepared?
    private var capture: Capture?
    /// Moves on every `cancel()`. A `prepare` or `start` that sees it change after an `await` gives up.
    private var epoch = 0
    private var interruptibles: [Int: @Sendable () -> Void] = [:]
    private var nextInterruptible = 0

    private struct Prepared {
        let locale: TranscriptLocale
        let transcriber: SpeechTranscriber
        let format: AVAudioFormat
    }

    init(audio: AudioSessionCoordinator = .shared) {
        self.audio = audio
    }

    // MARK: SpeechEngine

    func capabilities() async -> SpeechCapabilities {
        let available = SpeechTranscriber.isAvailable
        let locales = await SpeechTranscriber.supportedLocales.filter(Self.isChinese).compactMap { locale in
            TranscriptLocale(identifier: locale.identifier).map {
                SpeechCapabilities.Option(locale: $0, name: Locale.current.localizedString(forIdentifier: locale.identifier) ?? locale.identifier)
            }
        }
        return SpeechCapabilities(
            supported: available,
            reason: available ? nil : SpeechEngineError.deviceUnsupported.errorDescription,
            locales: locales,
            microphoneGranted: AVAudioApplication.shared.recordPermission == .granted)
    }

    func prepare(locale: TranscriptLocale, progress: @escaping @Sendable (Double) -> Void) async throws {
        let epoch = epoch
        prepared = nil
        // The prompt shows the first time only; afterwards this returns at once.
        let granted = try await interruptible { await AVAudioApplication.requestRecordPermission() }
        try check(epoch)
        guard granted else { throw SpeechEngineError.permissionDenied }
        guard SpeechTranscriber.isAvailable else { throw SpeechEngineError.deviceUnsupported }
        let supported = await SpeechTranscriber.supportedLocales
        try check(epoch)
        guard let match = supported.first(where: { $0.identifier == locale.identifier && Self.isChinese($0) }) else {
            throw SpeechEngineError.localeUnsupported(locale)
        }

        // One reservation at a time: let go of another locale before taking this one.
        if let reserved, reserved.identifier != match.identifier {
            self.reserved = nil
            _ = await AssetInventory.release(reservedLocale: reserved)
            try check(epoch)
        }
        if reserved == nil {
            do { _ = try await AssetInventory.reserve(locale: match) } catch {
                throw SpeechEngineError.failed(error.localizedDescription)
            }
            reserved = match
            try check(epoch)
        }

        // Flutter's options plus `.fastResults`: gate 5 found provisional text took too long to appear.
        let transcriber = SpeechTranscriber(locale: match, transcriptionOptions: [],
                                            reportingOptions: [.volatileResults, .fastResults], attributeOptions: [.audioTimeRange])
        let request: AssetInstallationRequest?
        do { request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) } catch {
            throw SpeechEngineError.modelNeedsDownload
        }
        try check(epoch)
        if let request {
            progress(0)
            let observation = request.progress.observe(\.fractionCompleted) { reported, _ in progress(reported.fractionCompleted) }
            defer { observation.invalidate() }
            do {
                try await interruptible { try await request.downloadAndInstall() }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw SpeechEngineError.modelNeedsDownload
            }
            try check(epoch)
            progress(1)
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw SpeechEngineError.audioUnavailable("No compatible transcription audio format is available.")
        }
        try check(epoch)
        prepared = Prepared(locale: locale, transcriber: transcriber, format: format)
    }

    func start(locale: TranscriptLocale) async throws -> AsyncStream<SpeechEvent> {
        let epoch = epoch
        guard let prepared, prepared.locale == locale else {
            throw SpeechEngineError.failed("Transcription was not prepared.")
        }
        // A transcriber belongs to one analyzer; the next session prepares a new one.
        self.prepared = nil

        do { try audio.recordingStarted() } catch {
            throw SpeechEngineError.audioUnavailable(error.localizedDescription)
        }
        let capture = Capture(audio: audio, format: prepared.format)
        self.capture = capture
        do {
            try await capture.begin(transcriber: prepared.transcriber)
            try check(epoch)
        } catch {
            await end(capture)
            if error is CancellationError { throw error }
            throw (error as? SpeechEngineError) ?? .audioUnavailable(error.localizedDescription)
        }
        // From here on interruptions and route changes describe this capture (the contract: none
        // are reported before `start` returns).
        capture.startReportingAudioEvents()
        return capture.events
    }

    func pause() async throws {
        guard let capture else { return }
        try capture.pause()
    }

    func resume() async throws {
        guard let capture else { return }
        try capture.resume()
    }

    func stop() async throws {
        guard let capture else { return }
        defer { if self.capture === capture { self.capture = nil } }
        try await capture.finish()
    }

    func cancel() async {
        epoch += 1
        let waiting = interruptibles.values
        interruptibles = [:]
        for interrupt in waiting { interrupt() }
        prepared = nil
        if let capture {
            self.capture = nil
            await end(capture)
        }
        if let reserved {
            self.reserved = nil
            _ = await AssetInventory.release(reservedLocale: reserved)
        }
    }

    // MARK: Helpers

    private func end(_ capture: Capture) async {
        if self.capture === capture { self.capture = nil }
        await capture.abandon()
    }

    private func check(_ epoch: Int) throws {
        if epoch != self.epoch || Task.isCancelled { throw CancellationError() }
    }

    /// Runs `operation` so that `cancel()` (or cancelling the caller) makes this return at once with
    /// `CancellationError`, even if `operation` itself never notices: the microphone prompt and a
    /// model download do not. The operation is left to finish on its own; its result is dropped.
    private func interruptible<T: Sendable>(_ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        let box = ResumeOnce<T>()
        let id = nextInterruptible
        nextInterruptible += 1
        interruptibles[id] = { box.resume(with: .failure(CancellationError())) }
        defer { interruptibles[id] = nil }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                box.set(continuation)
                Task {
                    do { box.resume(with: .success(try await operation())) } catch { box.resume(with: .failure(error)) }
                }
            }
        } onCancel: {
            box.resume(with: .failure(CancellationError()))
        }
    }

    private static func isChinese(_ locale: Locale) -> Bool {
        locale.language.languageCode?.identifier == "zh"
    }
}

/// A continuation that resumes once, whichever of the operation, `cancel()` or task cancellation
/// gets there first. A resume that comes before the continuation is set is kept for it.
private final class ResumeOnce<T: Sendable>: Sendable {
    private enum State {
        case waiting
        case parked(CheckedContinuation<T, any Error>)
        case resolved(Result<T, any Error>)
        case done
    }

    private let state = Mutex<State>(.waiting)

    func set(_ continuation: CheckedContinuation<T, any Error>) {
        let early: Result<T, any Error>? = state.withLock { state in
            switch state {
            case .waiting: state = .parked(continuation); return nil
            case .resolved(let result): state = .done; return result
            case .parked, .done: return nil
            }
        }
        if let early { continuation.resume(with: early) }
    }

    func resume(with result: Result<T, any Error>) {
        let parked: CheckedContinuation<T, any Error>? = state.withLock { state in
            switch state {
            case .waiting: state = .resolved(result); return nil
            case .parked(let continuation): state = .done; return continuation
            case .resolved, .done: return nil
            }
        }
        parked?.resume(with: result)
    }
}

/// A microphone buffer crossing from the real-time thread to the converter task. The tap's buffer
/// is reused by Core Audio, so it is copied first; the copy has one owner at a time.
private struct AudioChunk: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer
}

/// One recording's audio engine, analyzer, queues and tasks. Methods are called by the engine actor
/// one at a time (the session never overlaps `pause`, `resume` and `stop`); `abandon` may come at
/// any time and wins. Shared flags are behind locks because the tap, the converter, the results task
/// and notifications read them from their own threads.
private final class Capture: @unchecked Sendable {
    let events: AsyncStream<SpeechEvent>

    private let audio: AudioSessionCoordinator
    private let format: AVAudioFormat
    private let eventSink: AsyncStream<SpeechEvent>.Continuation
    private let engine = AVAudioEngine()
    private var analyzer: SpeechAnalyzer?
    private var bufferSink: AsyncStream<AudioChunk>.Continuation?
    private var inputSink: AsyncStream<AnalyzerInput>.Continuation?
    private var converter: Task<Void, Never>?
    private var results: Task<Void, Never>?
    private let observers = Mutex<[any NSObjectProtocol]>([])
    private let holdsAudioSession = Mutex(true)
    private let tapInstalled = Mutex(false)
    private let reportsAudioEvents = Mutex(false)
    private let hasFailed = Mutex(false)

    init(audio: AudioSessionCoordinator, format: AVAudioFormat) {
        self.audio = audio
        self.format = format
        (events, eventSink) = AsyncStream.makeStream(of: SpeechEvent.self, bufferingPolicy: .unbounded)
    }

    /// Sets up conversion, starts the analyzer, installs the tap and starts the microphone. Throws
    /// with nothing left running for the caller to clean up beyond `abandon()`.
    func begin(transcriber: SpeechTranscriber) async throws {
        let source = engine.inputNode.outputFormat(forBus: 0)
        guard source.sampleRate > 0, source.channelCount > 0,
              let converter = AVAudioConverter(from: source, to: format) else {
            throw SpeechEngineError.audioUnavailable("The microphone audio format cannot be converted.")
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        self.analyzer = analyzer
        let (inputs, inputSink) = AsyncStream.makeStream(of: AnalyzerInput.self, bufferingPolicy: .bufferingOldest(128))
        self.inputSink = inputSink
        let (buffers, bufferSink) = AsyncStream.makeStream(of: AudioChunk.self, bufferingPolicy: .bufferingOldest(128))
        self.bufferSink = bufferSink

        results = Task.detached { [self] in
            do {
                for try await result in transcriber.results {
                    let range = result.range
                    guard let parsed = SpeechResult(text: String(result.text.characters),
                                                    startSeconds: range.start.seconds,
                                                    endSeconds: CMTimeRangeGetEnd(range).seconds,
                                                    isFinal: result.isFinal) else {
                        fail(.invalidTimestamp)
                        return
                    }
                    eventSink.yield(.result(parsed))
                }
            } catch is CancellationError {
                // Abandoned: the event stream is already finished.
            } catch {
                fail(.failed(error.localizedDescription))
            }
        }

        try await analyzer.start(inputSequence: inputs)

        let target = format
        self.converter = Task.detached { [self] in
            defer { inputSink.finish() }
            for await chunk in buffers {
                guard let converted = Self.convert(chunk.buffer, with: converter, from: source, to: target) else {
                    fail(.audioUnavailable("Audio conversion failed. Recording stopped; this session contains a gap."))
                    return
                }
                guard converted.frameLength > 0 else { continue }
                if case .dropped = inputSink.yield(AnalyzerInput(buffer: converted)) {
                    fail(.audioGap)
                    return
                }
            }
        }

        engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: source, block: Self.tap(into: bufferSink) { [weak self] in
            self?.fail(.audioGap)
        })
        tapInstalled.withLock { $0 = true }
        engine.prepare()
        do { try engine.start() } catch {
            throw SpeechEngineError.audioUnavailable(error.localizedDescription)
        }
    }

    func startReportingAudioEvents() {
        let center = NotificationCenter.default
        let report: @Sendable (Notification) -> Void = { [weak self] notification in self?.audioChanged(notification) }
        let names = [AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification,
                     AVAudioSession.mediaServicesWereResetNotification]
        observers.withLock { tokens in
            tokens = names.map { center.addObserver(forName: $0, object: nil, queue: nil, using: report) }
        }
        reportsAudioEvents.withLock { $0 = true }
    }

    /// Microphone off, analyzer kept. If iOS will not turn the session off, the microphone goes
    /// back on and the error is thrown (Flutter did the same).
    func pause() throws {
        engine.pause()
        do { try audio.recordingPaused() } catch {
            try? engine.start()
            throw SpeechEngineError.audioUnavailable(error.localizedDescription)
        }
    }

    func resume() throws {
        do {
            try audio.recordingResumed()
            try engine.start()
        } catch {
            try? audio.recordingPaused()
            throw SpeechEngineError.audioUnavailable(error.localizedDescription)
        }
    }

    /// The graceful finish: microphone off, the queues drained into the analyzer, the analyzer
    /// finalized, every result delivered, then the stream finished. `abandon()` cuts it short.
    func finish() async throws {
        reportsAudioEvents.withLock { $0 = false }
        haltMicrophone()
        bufferSink?.finish()
        await converter?.value
        do {
            try await analyzer?.finalizeAndFinishThroughEndOfInput()
        } catch {
            await abandon()
            throw SpeechEngineError.failed(error.localizedDescription)
        }
        await results?.value
        eventSink.finish()
        releaseResources()
    }

    /// The hard stop: safe at any time and more than once. The audio session is let go before the
    /// first `await`, so nothing of this capture can touch a later recording's session.
    func abandon() async {
        reportsAudioEvents.withLock { $0 = false }
        haltMicrophone()
        releaseResources()
        bufferSink?.finish()
        inputSink?.finish()
        converter?.cancel()
        eventSink.finish()
        await analyzer?.cancelAndFinishNow()
        results?.cancel()
    }

    // MARK: Private

    private func haltMicrophone() {
        engine.stop()
        let installed = tapInstalled.withLock { installed in defer { installed = false }; return installed }
        if installed { engine.inputNode.removeTap(onBus: 0) }
    }

    private func releaseResources() {
        let tokens = observers.withLock { tokens in defer { tokens = [] }; return tokens }
        tokens.forEach(NotificationCenter.default.removeObserver)
        let held = holdsAudioSession.withLock { held in defer { held = false }; return held }
        if held { audio.recordingEnded() }
    }

    /// Reports a failure once. The session then calls `cancel()`, which abandons this capture.
    private func fail(_ error: SpeechEngineError) {
        let first = hasFailed.withLock { failed in defer { failed = true }; return !failed }
        if first { eventSink.yield(.failed(error)) }
    }

    private func audioChanged(_ notification: Notification) {
        guard reportsAudioEvents.withLock({ $0 }), let event = Self.event(for: notification) else { return }
        eventSink.yield(event)
    }

    private static func event(for notification: Notification) -> SpeechEvent? {
        let info = notification.userInfo
        switch notification.name {
        case AVAudioSession.interruptionNotification:
            guard let raw = info?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return nil }
            switch type {
            case .began: return .interruptionBegan
            case .ended:
                let options = (info?[AVAudioSessionInterruptionOptionKey] as? UInt).map(AVAudioSession.InterruptionOptions.init) ?? []
                return .interruptionEnded(shouldResume: options.contains(.shouldResume))
            @unknown default: return nil
            }
        case AVAudioSession.routeChangeNotification:
            guard let raw = info?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return nil }
            switch reason {
            case .oldDeviceUnavailable: return .routeChanged(.oldDeviceUnavailable)
            case .newDeviceAvailable: return .routeChanged(.newDeviceAvailable)
            case .noSuitableRouteForCategory: return .routeChanged(.noSuitableRouteForCategory)
            case .routeConfigurationChange: return .routeChanged(.routeConfigurationChange)
            default: return .routeChanged(.other)
            }
        case AVAudioSession.mediaServicesWereResetNotification:
            return .mediaServicesReset
        default:
            return nil
        }
    }

    /// Built outside any actor: Core Audio calls the tap on its real-time thread, and a closure that
    /// inherited the engine actor's isolation would trap there. It copies the buffer (Core Audio
    /// reuses it) and queues the copy; a full queue or a failed copy is a gap.
    private static func tap(into sink: AsyncStream<AudioChunk>.Continuation,
                            onGap: @escaping @Sendable () -> Void) -> AVAudioNodeTapBlock {
        { buffer, _ in
            guard let copy = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: buffer.frameLength) else {
                onGap()
                return
            }
            copy.frameLength = buffer.frameLength
            let source = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
            let destination = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
            for index in source.indices {
                if let from = source[index].mData, let to = destination[index].mData {
                    memcpy(to, from, Int(source[index].mDataByteSize))
                }
            }
            if case .dropped = sink.yield(AudioChunk(buffer: copy)) { onGap() }
        }
    }

    /// The microphone's format to the analyzer's. Nil when the converter fails.
    private static func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter,
                                from source: AVAudioFormat, to target: AVAudioFormat) -> AVAudioPCMBuffer? {
        let capacity = AVAudioFrameCount(ceil(Double(buffer.frameLength) * target.sampleRate / source.sampleRate)) + 256
        guard let converted = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return nil }
        var supplied = false
        var conversionError: NSError?
        let status = converter.convert(to: converted, error: &conversionError) { _, status in
            if supplied { status.pointee = .noDataNow; return nil }
            supplied = true
            status.pointee = .haveData
            return buffer
        }
        return status == .error ? nil : converted
    }
}
