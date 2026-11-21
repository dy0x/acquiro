import Foundation
import ListenKit
import Observation

/// App-owned so recording continues when the user leaves Listen.
@Observable @MainActor final class ListenModel {
    private let engine = AppleSpeechEngine()
    private var session: ListenSession?
    private var observer: Task<Void, Never>?
    private var opening = false
    private(set) var capabilities: SpeechCapabilities?
    private(set) var snapshot: ListenSnapshot?
    private(set) var openingError: String?
    private(set) var commandInFlight = false
    var chosenLocale: TranscriptLocale?

    var panel: ListenPanel? {
        guard let snapshot else { return nil }
        return ListenPanel(snapshot: snapshot, capabilities: capabilities, chosenLocale: chosenLocale,
                           commandInFlight: commandInFlight)
    }

    /// The strip shown above the tab bar on other tabs while a session is active.
    func recordingBar(onListenTab: Bool) -> RecordingBar? {
        RecordingBar(snapshot: snapshot, onListenTab: onListenTab, commandInFlight: commandInFlight)
    }

    func load() async {
        guard !opening else { return }
        opening = true
        defer { opening = false }
        capabilities = await engine.capabilities()
        guard session == nil else { return }
        do {
            let directory = URL.applicationSupportDirectory.appendingPathComponent("Listen", isDirectory: true)
            let store = try await TranscriptStoreHandle.open(directory: directory)
            let session = ListenSession(engine: engine, store: store)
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

    func start() async {
        guard let session, !session.isBusy, let locale = panel?.selectedLocale else { return }
        // Preparation remains cancellable from the screen while Start waits on Apple's assets.
        do { try await session.start(locale: locale) } catch {
            openingError = error.localizedDescription
        }
    }

    func pauseOrResume() async {
        guard let session, !commandInFlight else { return }
        commandInFlight = true
        defer { commandInFlight = false }
        if snapshot?.status == .paused { await session.resume() } else { await session.pause() }
    }

    func stop() async {
        guard let session, !commandInFlight else { return }
        commandInFlight = true
        defer { commandInFlight = false }
        await session.stop()
    }

    // MARK: Saved transcripts

    /// Saved sessions without the one being recorded. Opening the store at launch has already
    /// closed any session the app never ended, as interrupted.
    func savedSessions() async throws -> [TranscriptSession] {
        try await openedSession().savedSessions()
    }

    func savedSession(_ id: UUID) async throws -> TranscriptSession? {
        try await openedSession().savedSession(id)
    }

    /// Throws `cannotDeleteActiveSession` for the session being recorded.
    func deleteSession(_ id: UUID) async throws {
        try await openedSession().deleteSession(id)
    }

    private func openedSession() async throws -> ListenSession {
        if session == nil { await load() }
        guard let session else { throw TranscriptsUnavailable(message: openingError ?? "Could not open transcripts.") }
        return session
    }
}

struct TranscriptsUnavailable: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
