import ListenKit
import SettingsKit
import SwiftUI

/// The recording controls from `RecordingBar`: the bar above the tab bar at compact width, and
/// at regular width the floating island or the top of the transcript column.
struct RecordingAccessory: View {
    /// Showing or hiding the live transcript beside the reader, at regular width.
    enum ColumnToggle { case show, hide }

    let bar: RecordingBar
    var column: ColumnToggle?
    @Environment(AppModel.self) private var app
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        HStack(spacing: 4) {
            switch bar.offer {
            case .returnToTranscript:
                Button { app.tab = .listen } label: {
                    status(subtitle: placement != .inline).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Return to transcript")
                .accessibilityIdentifier("recording.return")
            case .pauseResume(let paused, let enabled):
                status(subtitle: false)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("recording.status")
                control(paused ? "play.fill" : "pause.fill") { Task { await app.listen.pauseOrResume() } }
                    .disabled(!enabled)
                    .accessibilityLabel(paused ? "Resume listening" : "Pause listening")
                    .accessibilityIdentifier("recording.pauseResume")
            }

            control("stop.fill") { Task { await app.listen.stop() } }
                .disabled(!bar.canStop)
                .accessibilityLabel("Stop and save transcript")
                .accessibilityIdentifier("recording.stop")

            if let column {
                let side = ReaderLayout.transcriptColumnSide(dictionary: app.settings.dictionarySide)
                control(side == .left ? "sidebar.leading" : "sidebar.trailing") {
                    withAnimation(.snappy(duration: 0.3)) { app.transcriptBesideBible = column == .show }
                }
                .accessibilityLabel(column == .show ? "Show transcript" : "Hide transcript")
                .accessibilityIdentifier(column == .show ? "recording.showColumn" : "recording.hideColumn")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
    }

    private func status(subtitle: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: bar.isListening ? "mic.fill" : "mic.slash.fill")
                .foregroundStyle(bar.isListening ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                .symbolEffect(.pulse, isActive: bar.isListening)
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 0) {
                Text(bar.label).font(.subheadline).lineLimit(1)
                if subtitle {
                    Text("Return to transcript").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func control(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// The recording controls floating over the page at regular width, when the transcript is not
/// beside the reader. The same glass as the tab bar, sized to its controls.
struct RecordingIsland: View {
    let bar: RecordingBar
    let offersColumn: Bool

    var body: some View {
        RecordingAccessory(bar: bar, column: offersColumn ? .show : nil)
            .frame(width: offersColumn ? 340 : 296, height: 52)
            .glassEffect(.regular, in: .capsule)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("recording.island")
    }
}
