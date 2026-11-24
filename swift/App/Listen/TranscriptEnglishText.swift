import ListenKit
import SwiftUI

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
                guard !Task.isCancelled else { return }
                line.finished(.success(english))
            } catch {
                guard !Task.isCancelled else { return }
                line.finished(.failure(error))
            }
        }
    }
}
