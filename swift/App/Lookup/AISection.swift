import LookupKit
import AIKit
import DictionaryKit
import SettingsKit
import SwiftUI

struct AISection: View {
    let selection: WordSelection
    let lookup: LookupModel
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors
    @State private var attempt = UUID()

    private struct Run: Equatable {
        let request: AIRequest
        let attempt: UUID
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
                // The task sits on this VStack, not on the switch: a modifier on a Group goes to
                // whichever branch is showing, so each change of phase would end that branch's
                // task and start another, which asks again (and a failure, never cached, would
                // send a new paid request each time). The VStack keeps one identity across
                // phases, so the task restarts only when its id changes.
                VStack(alignment: .leading, spacing: 0) {
                    switch lookup.answers.phase(for: request) {
                    case .loading:
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                            .accessibilityLabel("Asking AI")
                    case .failed(let error):
                        problem(AIProblem(error: error))
                    case .answered(let content):
                        if let empty = content.problem {
                            problem(empty)
                        } else {
                            AIAnswerView(title: request.task.answerTitle, content: content)
                        }
                    }
                }
                .task(id: Run(request: request, attempt: attempt)) { await lookup.answers.run(request, attempt: attempt) }
            } else if let hint = AIProblem(readiness: readiness) {
                problem(hint)
            }
        }
    }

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
        case .retryRequest: attempt = UUID()
        case .reloadKeys:
            lookup.ai.reload()
            attempt = UUID()
        case .recheckOnDevice: lookup.ai.refreshOnDevice()
        }
    }
}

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
                EmptyView()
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
