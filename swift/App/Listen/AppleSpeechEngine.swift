import AVFoundation
import CoreMedia
import Foundation
import ListenKit
import SettingsKit
import Speech
import Synchronization

actor AppleSpeechEngine: SpeechEngine {
    private let audio: AudioSessionCoordinator
    private var reserved: Locale?
    private var prepared: Prepared?
    private var capture: Capture?
    private var epoch = 0
    private var interruptibles: [Int: @Sendable () -> Void] = [:]
    private var nextInterruptible = 0

    private struct Prepared {
        let locale: TranscriptLocale
        let speechLocale: Locale
        let format: AVAudioFormat
    }

    /// Volatile results stay on in both modes. Faster adds Apple's fast results, which trade some
    /// accuracy for lower latency. The reporting options change neither the model nor the audio
    /// format, so `prepare` checks both with the Faster transcriber.
    private static func transcriber(_ locale: Locale, _ mode: TranscriptRecognitionMode) -> SpeechTranscriber {
        let reporting: Set<SpeechTranscriber.ReportingOption> = switch mode {
        case .faster: [.volatileResults, .fastResults]
        case .moreAccurate: [.volatileResults]
        }
        return SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: reporting,
                                 attributeOptions: [.audioTimeRange])
    }

    init(audio: AudioSessionCoordinator = .shared) {
        self.audio = audio
    }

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
        let granted = try await interruptible { await AVAudioApplication.requestRecordPermission() }
        try check(epoch)
        guard granted else { throw SpeechEngineError.permissionDenied }
        guard SpeechTranscriber.isAvailable else { throw SpeechEngineError.deviceUnsupported }
        let supported = await SpeechTranscriber.supportedLocales
        try check(epoch)
        guard let match = supported.first(where: { $0.identifier == locale.identifier && Self.isChinese($0) }) else {
            throw SpeechEngineError.localeUnsupported(locale)
        }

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

        let transcriber = Self.transcriber(match, .faster)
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
        prepared = Prepared(locale: locale, speechLocale: match, format: format)
    }

    func start(locale: TranscriptLocale, recognition: TranscriptRecognitionMode) async throws -> AsyncStream<SpeechEvent> {
        let epoch = epoch
        guard let prepared, prepared.locale == locale else {
            throw SpeechEngineError.failed("Transcription was not prepared.")
        }
        self.prepared = nil

        do { try audio.recordingStarted() } catch {
            throw SpeechEngineError.audioUnavailable(error.localizedDescription)
        }
        let capture = Capture(audio: audio, format: prepared.format)
        self.capture = capture
        do {
            try await capture.begin(transcriber: Self.transcriber(prepared.speechLocale, recognition))
            try check(epoch)
        } catch {
            await end(capture)
            if error is CancellationError { throw error }
            throw (error as? SpeechEngineError) ?? .audioUnavailable(error.localizedDescription)
        }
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

    private func end(_ capture: Capture) async {
        if self.capture === capture { self.capture = nil }
        await capture.abandon()
    }

    private func check(_ epoch: Int) throws {
        if epoch != self.epoch || Task.isCancelled { throw CancellationError() }
    }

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
    /// inherited the engine actor's isolation would trap there.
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
