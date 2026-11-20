import AIKit
import DictionaryKit
import SettingsKit
import SwiftUI

/// The AI section: Flutter's tool picker (Explain, Examples, Sentence, Translate) and the
/// answer for the selected word in its verse. A tool asks as soon as it shows, as Flutter's
/// does. The request runs in a task tied to the word, the tool and the settings, so another
/// word, another tool, leaving the section or closing the sheet cancels it; `AIAnswerLoader`
/// keeps a late answer off screen. What to show for a missing setting or a failure comes from
/// `AIProblem`; this view only draws it.
struct AISection: View {
    let selection: WordSelection
    let lookup: LookupModel
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors
    /// Retry asks again for the same request, so it restarts the task by changing its id.
    @State private var attempt = 0

    /// What the task restarts on.
    private struct Run: Equatable {
        let request: AIRequest
        let attempt: Int
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("AI tool", selection: Binding(get: { lookup.aiTool }, set: lookup.selectAITool)) {
                ForEach(AITask.panelOrder, id: \.self) { tool in
                    Text(tool.toolLabel).tag(tool)
                }
            }
            .pickerStyle(.segmented)

            let readiness = lookup.ai.readiness
            if case .ready(let configuration) = readiness {
                let request = AIRequest(task: lookup.aiTool, selection: AISelection(selection), configuration: configuration)
                Group {
                    switch lookup.answers.phase(for: request) {
                    case .loading:
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                            .accessibilityLabel("Asking AI")
                    case .failed(let error):
                        problem(AIProblem(error: error))
                    case .answered(let content):
                        AIAnswerView(title: request.task.answerTitle, content: content)
                    }
                }
                .task(id: Run(request: request, attempt: attempt)) { await lookup.answers.run(request) }
            } else if let hint = AIProblem(readiness: readiness) {
                problem(hint)
            }
        }
    }

    /// Flutter's error view: the message and Retry, plus a way to More → AI API when the
    /// message sends the reader there.
    private func problem(_ problem: AIProblem) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.circle")
                .font(.title2)
                .foregroundStyle(colors.muted)
                .accessibilityHidden(true)
            Text(problem.message)
                .font(.callout)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                if problem.recovery != .none {
                    Button("Retry") { recover(problem.recovery) }
                        .buttonStyle(.bordered)
                        .tint(colors.accent)
                }
                if problem.opensSettings {
                    Button("Open AI API", action: model.openAISettings)
                        .buttonStyle(.bordered)
                        .tint(colors.accent)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }

    private func recover(_ recovery: AIProblem.Recovery) {
        switch recovery {
        case .none: return
        case .retryRequest: attempt += 1
        // The Keychain may have refused while the phone was locked; read it again, then ask.
        case .reloadKeys:
            lookup.ai.reload()
            attempt += 1
        case .recheckOnDevice: lookup.ai.refreshOnDevice()
        }
    }
}

extension AISelection {
    /// The selected word as Flutter's `ReaderSelection` hands it to `AiService`: the
    /// dictionary reading and meanings (圣经's scriptural sense first), and the whole verse
    /// with where the word starts in it.
    init(_ word: WordSelection) {
        let definition = word.entry.map { WordDefinition(entry: $0, selectedText: word.text, inBible: true) }
        self.init(selectedText: word.text, reading: definition?.reading ?? "", glosses: definition?.glosses ?? [],
                  verseContext: word.verseText, verseContextSelectionStart: word.range.lowerBound,
                  language: .chineseCUV, isTranscript: false)
    }
}

/// One answer, laid out as Flutter's `_StructuredAiView`: a heading, then cards for labeled
/// lines, sentence pairs or phrases, or the text as it came. Bold from the model is drawn
/// from `InlineSegment`s; nothing is parsed as Markdown.
private struct AIAnswerView: View {
    let title: String
    let content: AIAnswerContent
    @Environment(\.readerColors) private var colors
    @Environment(\.readerTypeface) private var typeface
    @ScaledMetric(relativeTo: .body) private var exampleSize = 18.0
    @ScaledMetric(relativeTo: .body) private var phraseSize = 19.0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading(title)
            switch content {
            case .sections(let sections):
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                        VStack(alignment: .leading, spacing: 6) {
                            heading(section.label)
                            inline(section.segments).font(.body).lineSpacing(4)
                        }
                    }
                }
            case .examples(let pairs):
                rows(pairs) { pair in
                    Text(pair.source).font(typeface.font(size: exampleSize)).lineSpacing(exampleSize * 0.5)
                    Text(pair.english).font(.subheadline).foregroundStyle(colors.muted)
                }
            case .noExamples:
                Text(AIAnswerContent.noExamplesMessage).foregroundStyle(colors.muted)
            case .breakdown(let items):
                rows(items) { item in
                    Text(item.segment).font(typeface.font(size: phraseSize)).fontWeight(.semibold)
                    inline(item.meaningSegments).font(.body)
                    if !item.explanation.isEmpty {
                        inline(item.explanationSegments).font(.subheadline).foregroundStyle(colors.muted)
                    }
                }
            case .plain(let segments):
                inline(segments).font(.body).lineSpacing(6)
            }
        }
        .textSelection(.enabled)
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .tracking(0.3)
            .foregroundStyle(colors.muted)
            .accessibilityAddTraits(.isHeader)
    }

    /// Items with a divider under each, as Flutter's example and breakdown cards.
    private func rows<Item, Row: View>(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 4) { row(item) }
                Divider().overlay(colors.divider)
            }
        }
    }

    private func inline(_ segments: [InlineSegment]) -> Text {
        var text = AttributedString()
        for segment in segments {
            var part = AttributedString(segment.text)
            if segment.style == .bold { part.inlinePresentationIntent = .stronglyEmphasized }
            text += part
        }
        return Text(text)
    }
}
