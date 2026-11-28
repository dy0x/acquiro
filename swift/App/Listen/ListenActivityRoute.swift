import ListenKit

/// Where the Live Activity's Pause/Resume and Stop land in the app: the same `Listen` actions
/// as the recording bar.
@MainActor enum ListenActivityRoute {
    static weak var listen: Listen?

    static func pauseOrResume() async { await listen?.pauseOrResume() }
    static func stop() async { await listen?.stop() }
}
