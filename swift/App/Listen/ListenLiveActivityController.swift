import ActivityKit
import Foundation
import ListenKit
import UIKit

/// Shows `Listen.liveActivity` as a Live Activity: requested when a recording starts (the app is
/// in the foreground then, as ActivityKit requires), updated only when the value changes, and
/// ended when the recording ends.
@MainActor final class ListenLiveActivityController {
    /// How long the ended activity stays on the Lock Screen saying "Transcript saved".
    private nonisolated static let endedLinger: TimeInterval = 60

    /// The ID, not the `Activity`, which is not `Sendable`: the helpers below look it up.
    private var activityID: String?
    private var shown: ListenLiveActivity?
    private var termination: (any NSObjectProtocol)?

    func follow(_ listen: Listen) async {
        termination = NotificationCenter.default.addObserver(
            forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { _ in
                Self.endAllBeforeExit()
            }
        // A recording never outlives the process, so any activity still here is left over from a
        // force quit or crash.
        await Self.endAll()
        for await content in Observations({ @MainActor in listen.liveActivity }) {
            await show(content)
        }
    }

    private func show(_ content: ListenLiveActivity?) async {
        guard let content, !content.isFinished else {
            let ending = activityID
            activityID = nil
            shown = nil
            if let ending { await Self.end(ending, showing: content) }
            return
        }
        guard content != shown else { return }
        shown = content
        if let activityID {
            await Self.update(activityID, to: content)
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        // Fails if Live Activities are off for the app or the system limit is reached; the
        // recording bar still shows the recording.
        activityID = try? Activity.request(attributes: ListenActivityAttributes(),
                                           content: ActivityContent(state: content, staleDate: nil), pushType: nil).id
    }

    private nonisolated static func activity(_ id: String) -> Activity<ListenActivityAttributes>? {
        Activity<ListenActivityAttributes>.activities.first { $0.id == id }
    }

    private nonisolated static func update(_ id: String, to content: ListenLiveActivity) async {
        await activity(id)?.update(ActivityContent(state: content, staleDate: nil))
    }

    /// A finished recording stays on the Lock Screen for a minute; a cancelled one goes at once.
    private nonisolated static func end(_ id: String, showing content: ListenLiveActivity?) async {
        await activity(id)?.end(content.map { ActivityContent(state: $0, staleDate: nil) },
                                dismissalPolicy: content == nil ? .immediate : .after(.now.addingTimeInterval(endedLinger)))
    }

    private nonisolated static func endAll() async {
        for activity in Activity<ListenActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// iOS posts `willTerminate` when the user swipes away an app that is running in the
    /// background, as Listen is while it records. Waits up to two seconds for the activity to end;
    /// if the process is gone first, the next launch ends it.
    private nonisolated static func endAllBeforeExit() {
        let ended = DispatchSemaphore(value: 0)
        Task.detached {
            await endAll()
            ended.signal()
        }
        _ = ended.wait(timeout: .now() + 2)
    }
}
