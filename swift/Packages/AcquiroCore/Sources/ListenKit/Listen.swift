import Foundation
import Observation
import SettingsKit

/// Listen once the app is running: the recording, what the Listen tab and the recording bar show,
/// and the saved transcripts. It opens the transcript store on the first `load()` and keeps the
/// one `ListenSession` from then on.
@Observable @MainActor public final class Listen {
    public var chosenLocale: TranscriptLocale?
    /// Why the transcripts could not be opened. The Listen tab offers Retry, which is `load()`.
    public private(set) var openingError: String?
    private(set) var snapshot: ListenSnapshot? { didSet {
        if snapshot?.session?.id != oldValue?.session?.id { transcriptLines = TranscriptLines() }
        transcriptLines.update(snapshot?.session?.segments ?? [])
        followRecording()
    } }
    public private(set) var transcriptLines = TranscriptLines()
    private(set) var capabilities: SpeechCapabilities?
    /// A pause, resume or stop is running. Start is not gated by it, so Cancel stays available
    /// while a recording is preparing.
    private(set) var commandInFlight = false { didSet { followRecording() } }
    /// What the Live Activity shows. Nil when nothing is recording; finished once the recording
    /// ends, until the next one starts. Reassigned only when it changes.
    public private(set) var liveActivity: ListenLiveActivity?

    @ObservationIgnored private let engine: any SpeechEngine
    @ObservationIgnored private let openStore: @Sendable () async throws -> any TranscriptStoring
    @ObservationIgnored private let recognition: @MainActor () -> TranscriptRecognitionMode
    @ObservationIgnored private var session: ListenSession?
    @ObservationIgnored private var observer: Task<Void, Never>?
    @ObservationIgnored private var opening = false
    @ObservationIgnored private let now: @MainActor () -> Date

    /// `openStore` runs on the first `load()`, and again on a later one only if it failed.
    /// `recognition` is read at each Start.
    public init(engine: any SpeechEngine, openStore: @escaping @Sendable () async throws -> any TranscriptStoring,
                recognition: @escaping @MainActor () -> TranscriptRecognitionMode = { .faster },
                now: @escaping @MainActor () -> Date = { Date() }) {
        self.engine = engine
        self.now = now
        self.openStore = openStore
        self.recognition = recognition
    }

    /// False from preparing until the transcript is saved: a recording keeps the mode it started with.
    public var canChangeRecognition: Bool { !(status?.isActive ?? false) }

    /// Nil until the transcripts are open.
    public var status: TranscriptionStatus? { snapshot?.status }

    /// Nil until the transcripts are open.
    public var panel: ListenPanel? {
        guard let snapshot else { return nil }
        return ListenPanel(snapshot: snapshot, capabilities: capabilities, chosenLocale: chosenLocale,
                           commandInFlight: commandInFlight)
    }

    /// Nil when nothing is recording.
    public func recordingBar(onListenTab: Bool) -> RecordingBar? {
        RecordingBar(snapshot: snapshot, onListenTab: onListenTab, commandInFlight: commandInFlight)
    }

    private func followRecording() {
        let next = ListenLiveActivity.next(after: liveActivity, snapshot: snapshot, commandInFlight: commandInFlight, now: now(), lines: transcriptLines)
        if next != liveActivity { liveActivity = next }
    }

    public func load() async {
        guard !opening else { return }
        opening = true
        defer { opening = false }
        capabilities = await engine.capabilities()
        guard session == nil else { return }
        do {
            let session = ListenSession(engine: engine, store: try await openStore(), recognition: recognition)
            self.session = session
            snapshot = session.snapshot
            openingError = nil
            observer = Task { [weak self] in
                for await snapshot in session.updates() {
                    guard let self else { return }
                    self.snapshot = snapshot
                }
            }
        } catch {
            openingError = "Could not open transcripts: \(error.localizedDescription)"
        }
    }

    public func start() async {
        guard let session, !session.isBusy, let locale = panel?.selectedLocale else { return }
        do { try await session.start(locale: locale) } catch {
            openingError = error.localizedDescription
        }
    }

    public func pauseOrResume() async {
        guard let session, !commandInFlight else { return }
        commandInFlight = true
        defer { commandInFlight = false }
        if snapshot?.status == .paused { await session.resume() } else { await session.pause() }
    }

    /// Stops the recording, or cancels one that is preparing.
    public func stop() async {
        guard let session, !commandInFlight else { return }
        commandInFlight = true
        defer { commandInFlight = false }
        await session.stop()
    }

    /// The saved transcripts, newest first, without the active recording.
    public func savedTranscripts() async throws -> [SavedTranscriptRow] {
        SavedTranscripts.rows(try await openedSession().savedSessions())
    }

    public func savedTranscript(_ id: UUID) async throws -> TranscriptSession? {
        try await openedSession().savedSession(id)
    }

    public func canDelete(_ id: UUID) -> Bool {
        snapshot?.activeSessionID != id
    }

    public func delete(_ id: UUID) async throws {
        try await openedSession().deleteSession(id)
    }

    private func openedSession() async throws -> ListenSession {
        if session == nil { await load() }
        guard let session else { throw TranscriptsUnavailable(message: openingError ?? "Could not open transcripts.") }
        return session
    }
}

private struct TranscriptsUnavailable: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
