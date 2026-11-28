import ActivityKit
import AppIntents
import ListenKit
import SwiftUI
import WidgetKit

@main
struct AcquiroWidgets: WidgetBundle {
    var body: some Widget {
        ListenActivityWidget()
    }
}

/// A recording on the Lock Screen and in the Dynamic Island. It uses the recording bar's symbols
/// and labels; red marks only a live microphone.
struct ListenActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ListenActivityAttributes.self) { context in
            LockScreenView(activity: context.state)
                .padding(16)
                .widgetURL(ListenLink.url)
        } dynamicIsland: { context in
            let activity = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    MicrophoneSymbol(activity: activity)
                        .font(.title2)
                        .frame(maxHeight: .infinity)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ElapsedText(activity: activity)
                        .font(.title2.weight(.semibold))
                        .frame(maxHeight: .infinity)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(activity.label)
                        .font(.headline)
                        .lineLimit(1)
                        .frame(maxHeight: .infinity)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        LatestLine(activity: activity, lines: 1)
                        Controls(activity: activity)
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                MicrophoneSymbol(activity: activity)
            } compactTrailing: {
                ElapsedText(activity: activity)
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: 52)
            } minimal: {
                MicrophoneSymbol(activity: activity)
            }
            .widgetURL(ListenLink.url)
            .keylineTint(activity.status == .listening ? .red : nil)
        }
    }
}

private struct LockScreenView: View {
    let activity: ListenLiveActivity

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                MicrophoneSymbol(activity: activity)
                    .font(.title3)
                Text(activity.label)
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 8)
                ElapsedText(activity: activity)
                    .font(.title3.weight(.semibold))
            }
            LatestLine(activity: activity, lines: 2)
            Controls(activity: activity)
        }
    }
}

private struct MicrophoneSymbol: View {
    let activity: ListenLiveActivity

    var body: some View {
        Image(systemName: symbol)
            .foregroundStyle(activity.status == .listening ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            .symbolEffect(.pulse, isActive: activity.status == .listening)
            .contentTransition(.symbolEffect(.replace))
            .accessibilityHidden(true)
    }

    private var symbol: String {
        switch activity.status {
        case .listening, .preparing, .saving: "mic.fill"
        case .paused, .stopped: "mic.slash.fill"
        case .saved: "checkmark.circle.fill"
        }
    }
}

/// A system timer, so the activity is not updated every second.
private struct ElapsedText: View {
    let activity: ListenLiveActivity

    var body: some View {
        if let elapsed = activity.elapsed {
            Text(timerInterval: elapsed.countingFrom...elapsed.countingFrom.addingTimeInterval(24 * 60 * 60),
                 pauseTime: elapsed.frozenAt, countsDown: false, showsHours: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .foregroundStyle(elapsed.frozenAt == nil ? .primary : .secondary)
                .accessibilityLabel("Elapsed time")
        }
    }
}

private struct LatestLine: View {
    let activity: ListenLiveActivity
    let lines: Int

    var body: some View {
        if let line = activity.latestLine {
            Text(line)
                .font(.title3)
                .lineLimit(lines)
                .truncationMode(.head)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if let waiting {
            Text(waiting)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Flutter's empty-transcript line while listening; nothing to say otherwise.
    private var waiting: String? {
        switch activity.status {
        case .preparing: "The Chinese model may need to download before your first session."
        case .listening: "Listening for Chinese speech…"
        case .paused, .saving, .saved, .stopped: nil
        }
    }
}

private struct Controls: View {
    let activity: ListenLiveActivity

    var body: some View {
        if !activity.isFinished {
            HStack(spacing: 10) {
                Button(intent: PauseOrResumeListeningIntent()) {
                    Label(activity.isPaused ? "Resume" : "Pause",
                          systemImage: activity.isPaused ? "play.fill" : "pause.fill")
                        .frame(maxWidth: .infinity)
                }
                .disabled(!activity.canPauseResume)
                .accessibilityLabel(activity.isPaused ? "Resume listening" : "Pause listening")

                Button(intent: StopListeningIntent()) {
                    Label("Stop", systemImage: "stop.fill")
                        .frame(maxWidth: .infinity)
                }
                .disabled(!activity.canStop)
                .accessibilityLabel("Stop and save transcript")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .font(.subheadline.weight(.semibold))
        }
    }
}
