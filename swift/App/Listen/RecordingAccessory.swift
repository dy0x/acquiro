import ListenKit
import SwiftUI

struct RecordingAccessory: View {
    let bar: RecordingBar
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
