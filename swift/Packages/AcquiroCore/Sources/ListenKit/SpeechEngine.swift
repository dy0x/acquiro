import Foundation

// The seam between Listen's logic and Apple's speech stack. `ListenSession` drives a
// `SpeechEngine`; slice 51 implements it over SpeechAnalyzer, SpeechTranscriber, AssetInventory
// and AVAudioEngine in the app target. Nothing in this file imports Speech or AVFoundation, so
// the whole state machine is tested on the Mac with a fake.

/// Everything Listen needs from the recognizer and the microphone.
///
/// ## Isolation
///
/// The protocol is `Sendable` and its methods are `nonisolated async`: an engine is an actor, or
/// a class that guards its own state, and it owns its audio threads. It never calls back into
/// `ListenSession`; everything it wants the session to know comes through the event stream (or
/// the `progress` closure during `prepare`). `ListenSession` is `@MainActor` and consumes the
/// stream there, so a result is handled on the main actor but never blocks audio capture: the
/// engine yields into an unbounded stream and carries on.
///
/// ## Contract
///
/// - **`capabilities()`** is a read. It can be called at any time, also while recording.
/// - **`prepare`** makes the engine ready for `locale`: asks for microphone permission (the first
///   time this shows iOS's prompt), checks the device and locale, reserves the locale and installs
///   the speech model, calling `progress` with 0...1 while Apple downloads it. It is checked again
///   before every session; a previous success is not assumed. It throws `SpeechEngineError`
///   (`permissionDenied`, `deviceUnsupported`, `localeUnsupported`, `modelNeedsDownload`).
///   `progress` may be called from any thread and is cheap.
/// - **`start`** begins capture and analysis for a locale that `prepare` accepted, and returns the
///   event stream. After it returns the microphone is live. If it throws, nothing is running.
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
///
/// ## Ordering the session guarantees
///
/// - `prepare`, `start`, `pause`, `resume` and `stop` are never in flight together, **also across
///   sessions**. The session sends them one at a time, in the order asked, each after the previous
///   has returned. A stop asked for during a pause or resume is sent after it. After a session
///   fails or times out, a new session's `prepare` is not called until every `pause`, `resume` and
///   `stop` of the old one has returned (the session waits for that, for a bounded time, and fails
///   the new start if the engine still has not answered). An engine need not guard against overlap.
/// - **A call that returns late must not be able to affect a later session.** `cancel()` is what
///   makes a call return, but a call may still be unwinding (`audioEngine.stop()`, deactivating the
///   audio session, releasing the analyzer) for a moment after `cancel()` returns. That tail runs
///   to completion before the next session's `prepare` is called, and it must touch only what the
///   old session owned: if the engine reuses an `AVAudioEngine` or the audio session between
///   sessions, the unwinding of the old call must not run against the new one.
/// - `cancel` and `capabilities` may be called while anything else is in flight. `cancel` is also
///   called alone and out of turn: that is the point of it.
/// - The engine may yield events at any time after `start` has returned, including while a call is
///   in flight.
/// - **Interruption, route-change and media-reset events describe the capture `start` returned.**
///   Report them only once capture is running, that is, not before `start` returns. A notification
///   that arrives while the engine is still starting is the engine's to deal with (ignore it, or
///   throw from `start`); the Flutter plugin ignored them until the state was `recording`. The
///   session cannot tell an early event from a late one: anything in the stream ends the session.
/// - A `pause` or `resume` that does not return within the session's `engineResponseTimeout`
///   (10 s by default) fails the session. They should take milliseconds.
///
/// ## Cancelling a `prepare` or `start`
///
/// When the user stops, or the caller of `start` is cancelled, while the session is preparing,
/// saving the new session's file or starting the engine, the session cancels its own task **and
/// calls `cancel()` at once**. A `prepare` that is waiting on the microphone prompt or a model
/// download need not notice task cancellation; it must end when `cancel()` is called. If
/// `prepare` finishes just as the cancellation arrives, the session calls `cancel()` once more
/// after it returns. If `start` finishes first, the session calls `cancel()` and deletes the
/// session file it had made.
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
    func start(locale: TranscriptLocale) async throws -> AsyncStream<SpeechEvent>
    func pause() async throws
    func resume() async throws
    func stop() async throws
    func cancel() async
}

/// What the device offers, for the Listen welcome state and the locale menu. Mirrors the Flutter
/// plugin's `capabilities` call.
public struct SpeechCapabilities: Equatable, Sendable {
    public struct Option: Equatable, Sendable {
        public let locale: TranscriptLocale
        /// The locale's name in the user's language, for the menu.
        public let name: String
        public init(locale: TranscriptLocale, name: String) {
            self.locale = locale
            self.name = name
        }
    }

    public let supported: Bool
    /// Why transcription cannot run, when `supported` is false.
    public let reason: String?
    /// Mandarin locales the recognizer reports (`zh` languages only), in the order it gave them.
    public let locales: [Option]
    public let microphoneGranted: Bool

    public init(supported: Bool, reason: String? = nil, locales: [Option] = [], microphoneGranted: Bool = false) {
        self.supported = supported
        self.reason = reason
        self.locales = locales
        self.microphoneGranted = microphoneGranted
    }
}

/// What a running engine tells the session. Interruptions are reported as they happen; the
/// session decides what they mean (see `ListenSession`).
public enum SpeechEvent: Equatable, Sendable {
    /// A recognizer result: provisional (it may still change) or final.
    case result(SpeechResult)
    /// Another app, a call or Siri took the audio session. `AVAudioSession.interruptionNotification`
    /// with type `began`.
    case interruptionBegan
    /// The interruption is over. The session does not restart the microphone because of it; this
    /// exists so the engine has one honest thing to report.
    case interruptionEnded(shouldResume: Bool)
    /// The audio route changed (headphones unplugged, Bluetooth connected).
    case routeChanged(SpeechRouteChangeReason)
    /// iOS reset its media services (`mediaServicesWereResetNotification`). Audio objects are gone.
    case mediaServicesReset
    /// The engine cannot continue: analysis died, audio buffers were dropped, a gap would be
    /// unmarked. The session keeps the final text it has, marks itself interrupted and saves.
    case failed(SpeechEngineError)
}

/// Why the audio route changed. The first four are the reasons that end a session, the same ones
/// the Flutter plugin stops for; anything else (a category change, wake from sleep, an override)
/// is `other` and is ignored.
public enum SpeechRouteChangeReason: Equatable, Sendable {
    case oldDeviceUnavailable
    case newDeviceAvailable
    case noSuitableRouteForCategory
    case routeConfigurationChange
    case other

    var endsSession: Bool { self != .other }
}

/// A recognizer result in the session's terms: milliseconds from the start of the audio, a range
/// that starts at or after zero and ends no earlier than it starts, and trimmed text.
///
/// The failable initializers are where the Flutter plugin's timestamp validation lives. An adapter
/// that cannot build one reports `SpeechEngineError.invalidTimestamp` instead.
public struct SpeechResult: Equatable, Sendable {
    /// Trimmed of whitespace and newlines. Can be empty: the recognizer sometimes finalizes
    /// nothing, and that still clears the provisional text it replaces.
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

    /// From a time range in seconds (`CMTimeRange` start and end `seconds`). Rejects what the
    /// plugin rejects: a value that is not finite, a start below zero, an end before the start, or
    /// an end too large to hold in milliseconds. Rounds to the nearest millisecond.
    public init?(text: String, startSeconds: Double, endSeconds: Double, isFinal: Bool) {
        guard startSeconds.isFinite, endSeconds.isFinite, startSeconds >= 0,
              endSeconds >= startSeconds, endSeconds < Double(Int.max / 1000) else { return nil }
        self.init(text: text, startMs: Int((startSeconds * 1000).rounded()),
                  endMs: Int((endSeconds * 1000).rounded()), isFinal: isFinal)
    }
}

/// Why an engine could not prepare, start or carry on. The first four are about readiness and
/// each wants a different thing from the user; the rest end a recording that was going.
public enum SpeechEngineError: Error, Equatable, Sendable {
    /// The user declined microphone access. Settings is the only way back.
    case permissionDenied
    /// `SpeechTranscriber.isAvailable` is false: this hardware cannot transcribe on device.
    case deviceUnsupported
    /// The recognizer does not offer this locale on this device.
    case localeUnsupported(TranscriptLocale)
    /// The speech model for the locale is not installed and could not be downloaded just now,
    /// most often because the phone is offline the first time.
    case modelNeedsDownload
    /// The audio session, engine or format could not be set up or kept. The text is already fit
    /// to show.
    case audioUnavailable(String)
    /// Capture or analysis fell behind and a buffer would have been lost. The engine stops instead
    /// of leaving a gap nobody can see.
    case audioGap
    /// A result carried a time range that cannot be a position in audio.
    case invalidTimestamp
    /// The engine did not answer a `pause` or `resume` in time. Raised by the session, not by
    /// engines.
    case notResponding
    /// The event stream finished while the session still expected results. Raised by the session,
    /// not by engines.
    case endedUnexpectedly
    /// Anything else, with a message already fit to show.
    case failed(String)
}

extension SpeechEngineError: LocalizedError {
    /// The texts are the Flutter plugin's where it had one.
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
