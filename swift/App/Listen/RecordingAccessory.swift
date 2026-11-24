import ListenKit
import SwiftUI

struct RecordingAccessory: View {
    let bar: RecordingBar
    @Environment(AppModel.self) private var app
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        HStack(spacing: 12) {
            Button { app.tab = .listen } label: {
                HStack(spacing: 12) {
                    Image(systemName: "mic.fill")
                        .foregroundStyle(.red)
                        .symbolEffect(.pulse, isActive: bar.canStop)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(bar.label).font(.subheadline).lineLimit(1)
                        if placement != .inline {
                            Text("Return to transcript").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Return to transcript")
            .accessibilityIdentifier("recording.return")

            Button { Task { await app.listen.stop() } } label: {
                Image(systemName: "stop.fill").frame(width: 32, height: 32).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(!bar.canStop)
            .accessibilityLabel("Stop and save transcript")
            .accessibilityIdentifier("recording.stop")
        }
        .padding(.horizontal, 16)
    }
}
