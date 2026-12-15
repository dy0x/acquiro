import ListenKit
import SettingsKit
import SwiftUI

extension View {
    /// Puts the live transcript beside the reader while recording at regular width, when the
    /// shell's placement says it fits (`ReaderLayout.recording`). The reader keeps the rest.
    func transcriptColumn() -> some View {
        modifier(TranscriptColumnLayout())
    }
}

private struct TranscriptColumnLayout: ViewModifier {
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        HStack(spacing: 0) {
            content
            // The transcript is on screen, so the bar offers Pause/Resume, as on Listen.
            if app.recordingPlacement == .transcriptColumn, let bar = app.listen.recordingBar(onListenTab: true) {
                TranscriptColumn(bar: bar)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.3), value: app.recordingPlacement == .transcriptColumn)
    }
}

/// The live transcript as on Listen, with the recording controls at its top. Its words open in
/// the reader's definition.
private struct TranscriptColumn: View {
    let bar: RecordingBar
    @Environment(AppModel.self) private var app
    @Environment(\.readerColors) private var colors

    var body: some View {
        VStack(spacing: 0) {
            RecordingAccessory(bar: bar, column: .hide)
                .frame(height: 52)
            Divider()
            if let transcript = app.listen.panel?.transcript {
                LiveTranscriptView(session: transcript.session, transcriptLines: app.listen.transcriptLines,
                                   isLive: transcript.isLive)
                    .id(transcript.session.id)
            } else {
                Text(bar.label)
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: ReaderLayout.transcriptColumnWidth)
        .readerBackground(colors)
        .overlay(alignment: .leading) { Divider().ignoresSafeArea() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("listen.column")
    }
}
