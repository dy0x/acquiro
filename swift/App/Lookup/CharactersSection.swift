import LookupKit
import ComponentsKit
import CoreText
import DictionaryKit
import SwiftUI
import UIKit

struct CharactersSection: View {
    let selection: WordSelection
    let lookup: LookupModel
    @Environment(\.readerColors) private var colors
    @Environment(\.readerTypeface) private var typeface
    @ScaledMetric(relativeTo: .title) private var characterSize = 28.0
    @ScaledMetric(relativeTo: .body) private var chipSize = 18.0
    @State private var summaries: (word: String, lines: [Unicode.Scalar: String])?
    @State private var alert: ComponentAlert?

    var body: some View {
        let content = CharactersContent(selection: selection.text, components: lookup.components ?? .loading)
        Group {
            switch content {
            case .noSelection:
                muted(ComponentsText.noSelection)
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .accessibilityLabel("Loading components")
            case .failed:
                VStack(spacing: 8) {
                    Text(ComponentsText.loadFailed)
                    Button(ComponentsText.retry, action: lookup.loadComponents)
                        .buttonStyle(.bordered)
                        .tint(colors.accent)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            case .breakdowns(let breakdowns, let showsSummaries):
                breakdownList(breakdowns, showsSummaries: showsSummaries)
            }
        }
        .task(id: selection.text) {
            if CharactersContent.needsComponents(selection: selection.text) { lookup.loadComponentsIfNeeded() }
            await loadSummaries(for: selection.text)
        }
        .alert(alert?.title ?? "", isPresented: Binding(get: { alert != nil }, set: { if !$0 { alert = nil } }),
               presenting: alert) { _ in
            Button(ComponentsText.close, role: .cancel) {}
        } message: { alert in
            Text(alert.message)
        }
    }

    private func breakdownList(_ breakdowns: [CharacterBreakdown], showsSummaries: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let entry = selection.entry,
               let first = WordDefinition(entry: entry, selectedText: selection.text, inBible: selection.inBible).glosses.first {
                muted(first).lineLimit(2)
            }
            ForEach(Array(breakdowns.enumerated()), id: \.offset) { index, breakdown in
                if index > 0 { Divider().overlay(colors.divider).padding(.top, 12) }
                character(breakdown, summary: showsSummaries ? summary(for: breakdown.character) : nil)
                    .padding(.top, 20)
            }
        }
    }

    private func character(_ breakdown: CharacterBreakdown, summary: String?) -> some View {
        let font = typeface.uiFont(size: chipSize) as CTFont
        return VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(breakdown.character.text)
                    .font(typeface.font(size: characterSize))
                    .accessibilityAddTraits(.isHeader)
                if let summary { muted(summary).lineLimit(2) }
            }
            .accessibilityElement(children: .combine)
            switch breakdown.content {
            case .components(let chips):
                ChipFlow(spacing: 8) {
                    ForEach(Array(chips.enumerated()), id: \.offset) { _, chip in
                        self.chip(chip, font: font)
                    }
                }
            case .breakdownUnavailable, .unavailable:
                if let message = breakdown.content.message { muted(message) }
            }
            ForEach(Array(breakdown.notes.enumerated()), id: \.offset) { _, note in
                muted(note.text(showingRadical: { GlyphCoverage.display($0, in: font) }))
            }
        }
    }

    @ViewBuilder private func chip(_ chip: CharacterBreakdown.Chip, font: CTFont) -> some View {
        switch chip.part {
        case .unknown:
            Button {
                alert = ComponentAlert(title: Part.unknownText, message: ComponentsText.unknownPartAlert)
            } label: {
                Text(chip.label)
                    .font(typeface.font(size: chipSize))
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(colors.muted)
            .accessibilityLabel("Unknown component")
            .accessibilityHint("Explains that this part is not in the dictionary's data")
        case .component(let scalar):
            let glyph = GlyphCoverage.display(scalar, in: font)
            Button {
                show(scalar, titled: glyph)
            } label: {
                Text(chip.label(showing: glyph))
                    .font(typeface.font(size: chipSize))
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(colors.accent)
            .accessibilityLabel(chip.isRadical ? "Component \(glyph), radical" : "Component \(glyph)")
            .accessibilityHint("Shows its standalone dictionary entry")
        }
    }

    private func muted(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(colors.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summary(for character: HanCharacter) -> String? {
        guard let summaries, summaries.word == selection.text else { return nil }
        return summaries.lines[character.scalar]
    }

    private func loadSummaries(for word: String) async {
        let characters = HanCharacter.selected(in: word)
        guard characters.count > 1 else { return }
        var lines: [Unicode.Scalar: String] = [:]
        for character in characters where lines[character.scalar] == nil {
            if let entry = await lookup.entry(for: character.text) { lines[character.scalar] = entry.characterSummary }
            if Task.isCancelled { return }
        }
        summaries = (word, lines)
    }

    private func show(_ component: Unicode.Scalar, titled title: String) {
        let word = selection.text
        Task {
            let entry = await lookup.componentEntry(for: String(component))
            guard lookup.isPresented, lookup.selection?.text == word else { return }
            alert = ComponentAlert(title: title, message: entry.alertMessage)
        }
    }
}

private struct ComponentAlert {
    let title: String
    let message: String
}

private struct ChipFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(for: subviews, width: proposal.width ?? .infinity)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(for: subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                var size = subviews[index].sizeThatFits(.unspecified)
                size.width = min(size.width, bounds.width)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func rows(for subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            var size = subviews[index].sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if !row.indices.isEmpty, row.width + spacing + size.width > width {
                rows.append(row)
                row = Row()
            }
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}
