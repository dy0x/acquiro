import AppIntents

// Both targets compile these, so the activity's buttons can name them. A `LiveActivityIntent`
// runs in the app's process, where `ListenActivityRoute` reaches the app's `Listen`; the
// extension's `ListenActivityRoute` is never called.

struct PauseOrResumeListeningIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause or Resume Listening"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await ListenActivityRoute.pauseOrResume()
        return .result()
    }
}

struct StopListeningIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop and Save Transcript"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await ListenActivityRoute.stop()
        return .result()
    }
}
