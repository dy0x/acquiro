import Foundation
import SettingsKit

/// - **`capabilities()`** is a read. It can be called at any time, also while recording.
/// - **`prepare`** makes the engine ready for `locale`: asks for microphone permission (the first
///   time this shows iOS's prompt), checks the device and locale, reserves the locale and installs
///   the speech model, calling `progress` with 0...1 while Apple downloads it. It is checked again
///   before every session; a previous success is not assumed. It throws `SpeechEngineError`
///   (`permissionDenied`, `deviceUnsupported`, `localeUnsupported`, `modelNeedsDownload`).
///   `progress` may be called from any thread and is cheap.
/// - **`start`** begins capture and analysis for a locale that `prepare` accepted, and returns the
///   event stream. After it returns the microphone is live. If it throws, nothing is running.
///   `recognition` holds for the whole session; a later choice applies from the next `start`.
///   The stream must not drop events: results are the transcript. Create it with an unbounded
///   buffer. Each `start` returns a stream of its own.
/// - **`pause`** turns the microphone off (the audio session is deactivated) and keeps the
///   analyzer. **`resume`** turns it on again. Each throws if iOS refuses, and then the engine
///   stays as it was.
/// - **`stop`** is a graceful finish and may be called while recording or paused. It stops capture,
///   asks the analyzer to finalize what it has heard, delivers the remaining results through the
///   stream, then finishes the stream, and returns when all of that is done. It can take as long
///   as the analyzer likes; `ListenSession` gives it 15 seconds.
/// - **`cancel`** is the hard stop and is always safe: before `start`, while `prepare`, `start`,
///   `pause`, `resume` or `stop` is in flight, after a failure or twice. It abandons pending
///   analysis, releases the microphone, the audio session and the locale, makes any in-flight
///   call return (throwing is fine) promptly and finishes the event stream. `ListenSession`
///   relies on that last point.
/// - **Never restart the microphone yourself.** After an interruption or a route change the
///   engine reports it and waits. The session ends and the user starts a new one.
/// - **A call that returns late must not be able to affect a later session.** `cancel()` is what
///   makes a call return, but a call may still be unwinding (`audioEngine.stop()`, deactivating the
///   audio session, releasing the analyzer) for a moment after `cancel()` returns. That tail runs
///   to completion before the next session's `prepare` is called, and it must touch only what the
///   old session owned: if the engine reuses an `AVAudioEngine` or the audio session between
///   sessions, the unwinding of the old call must not run against the new one.
/// - The engine may yield events at any time after `start` has returned, including while a call is
///   in flight.
/// - **Interruption, route-change and media-reset events describe the capture `start` returned.**
///   Report them only once capture is running, that is, not before `start` returns. A notification
///   that arrives while the engine is still starting is the engine's to deal with (ignore it, or
///   throw from `start`). The session cannot tell an early event from a late one: anything in the stream ends the session.
///
/// ## Who releases the locale
///
/// A successful `prepare` may leave the locale reserved with `AssetInventory`. The engine owns the
/// reservation: it holds at most one locale, releases the previous one when it prepares a
/// different locale, and releases it in `cancel()`. The session calls `cancel()` after a failure
/// and after a `prepare` or `start` that is abandoned; it does not call it after `stop` or after a
/// `prepare` of its own that succeeded. A reservation can therefore outlive a finished session.
/// That is intended (the next session reuses it, and it is one locale), not a leak.
public protocol SpeechEngine: Sendable {
    func capabilities() async -> SpeechCapabilities
    func prepare(locale: TranscriptLocale, progress: @escaping @Sendable (Double) -> Void) async throws
    func start(locale: TranscriptLocale, recognition: TranscriptRecognitionMode) async throws -> AsyncStream<SpeechEvent>
    func pause() async throws
    func resume() async throws
    func stop() async throws
    func cancel() async
}

public struct SpeechCapabilities: Equatable, Sendable {
    public struct Option: Equatable, Sendable {
        public let locale: TranscriptLocale
        public let name: String
        public init(locale: TranscriptLocale, name: String) {
            self.locale = locale
            self.name = name
        }
    }

    public let supported: Bool
    public let reason: String?
    public let locales: [Option]
    public let microphoneGranted: Bool

    public init(supported: Bool, reason: String? = nil, locales: [Option] = [], microphoneGranted: Bool = false) {
        self.supported = supported
        self.reason = reason
        self.locales = locales
        self.microphoneGranted = microphoneGranted
    }
}

public enum SpeechEvent: Equatable, Sendable {
    case result(SpeechResult)
    case interruptionBegan
    case interruptionEnded(shouldResume: Bool)
    case routeChanged(SpeechRouteChangeReason)
    case mediaServicesReset
    case failed(SpeechEngineError)
}

public enum SpeechRouteChangeReason: Equatable, Sendable {
    case oldDeviceUnavailable
    case newDeviceAvailable
    case noSuitableRouteForCategory
    case routeConfigurationChange
    case other

    var endsSession: Bool { self != .other }
}

public struct SpeechResult: Equatable, Sendable {
    public let text: String
    public let startMs: Int
    public let endMs: Int
    public let isFinal: Bool

    public init?(text: String, startMs: Int, endMs: Int, isFinal: Bool) {
        guard startMs >= 0, endMs >= startMs else { return nil }
        self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        self.startMs = startMs
        self.endMs = endMs
        self.isFinal = isFinal
    }

    public init?(text: String, startSeconds: Double, endSeconds: Double, isFinal: Bool) {
        guard startSeconds.isFinite, endSeconds.isFinite, startSeconds >= 0,
              endSeconds >= startSeconds, endSeconds < Double(Int.max / 1000) else { return nil }
        self.init(text: text, startMs: Int((startSeconds * 1000).rounded()),
                  endMs: Int((endSeconds * 1000).rounded()), isFinal: isFinal)
    }
}

public enum SpeechEngineError: Error, Equatable, Sendable {
    case permissionDenied
    case deviceUnsupported
    case localeUnsupported(TranscriptLocale)
    case modelNeedsDownload
    case audioUnavailable(String)
    case audioGap
    case invalidTimestamp
    case notResponding
    case endedUnexpectedly
    case failed(String)
}

extension SpeechEngineError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .permissionDenied: "Microphone access is required. Enable it in iOS Settings."
        case .deviceUnsupported: "On-device transcription is unavailable on this device."
        case .localeUnsupported: "This Mandarin locale is not supported on this device."
        case .modelNeedsDownload: "The Chinese speech model has to download first. Connect to the internet and try again."
        case .audioUnavailable(let message), .failed(let message): message
        case .audioGap: "Audio processing fell behind. Recording stopped; this session contains a gap."
        case .invalidTimestamp: "The recognizer returned an invalid audio timestamp."
        case .notResponding: "The microphone did not respond. Recording stopped; the transcript so far is saved."
        case .endedUnexpectedly: "Transcription stopped unexpectedly."
        }
    }
}
