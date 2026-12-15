import ListenKit
import SettingsKit
import SwiftUI

extension View {
    /// Puts the live transcript beside the reader while recording at regular width, when the
    /// shell's placement says it fits (`ReaderLayout.recording`), on the side away from the
    /// definition panel. The reader keeps the rest.
    func transcriptColumn() -> some View {
        modifier(TranscriptColumnLayout())
    }
}

private struct TranscriptColumnLayout: ViewModifier {
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        let side = ReaderLayout.transcriptColumnSide(dictionary: app.settings.dictionarySide)
        HStack(spacing: 0) {
            if side == .left { column(side) }
            content
            if side == .right { column(side) }
        }
        .animation(.snappy(duration: 0.3), value: app.recordingPlacement == .transcriptColumn)
    }

    /// The transcript is on screen, so the bar offers Pause/Resume, as on Listen.
    @ViewBuilder private func column(_ side: DictionarySide) -> some View {
        if app.recordingPlacement == .transcriptColumn, let bar = app.listen.recordingBar(onListenTab: true) {
            TranscriptColumn(bar: bar, side: side)
                .transition(.move(edge: side == .left ? .leading : .trailing).combined(with: .opacity))
        }
    }
}

/// The live transcript as on Listen, with the recording controls at its top. Its words open in
/// the reader's definition.
private struct TranscriptColumn: View {
    let bar: RecordingBar
    let side: DictionarySide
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
        .overlay(alignment: side == .left ? .trailing : .leading) { Divider().ignoresSafeArea() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("listen.column")
    }
}
