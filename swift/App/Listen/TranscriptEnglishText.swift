import ListenKit
import SwiftUI

/// The English under one transcript passage, from the shared translation queue. The view lives
/// as long as the passage id, so a revised passage keeps its English until the new English
/// arrives; its request is keyed by the text, so the old one is cancelled.
struct TranscriptEnglishText: View {
    let passage: TranscriptSegment
    let locale: TranscriptLocale
    let pointSize: CGFloat
    @Environment(AppModel.self) private var app
    @State private var line = TranscriptEnglishLine()

    var body: some View {
        let model = app.transcript
        Group {
            switch line.display {
            case .translating:
                Text("Translating…").font(.footnote).foregroundStyle(.secondary)
            case .english(let english):
                Text(english)
                    .font(.system(size: pointSize))
                    .lineSpacing(pointSize * 0.3)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            case .unavailable(let reason):
                Label(reason, systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: TranscriptEnglishLine.Request(text: passage.text, isFinal: passage.isFinal,
                                                revision: model.translationRevision)) {
            do {
                let english = try await model.queue.translate(passage.text, locale: locale, isFinal: passage.isFinal)
                // A translator that ignored cancellation must not show English for older text.
                guard !Task.isCancelled else { return }
                line.finished(.success(english))
            } catch {
                // An error from a request already replaced must not hide the English on screen.
                guard !Task.isCancelled else { return }
                line.finished(.failure(error))
            }
        }
    }
}
