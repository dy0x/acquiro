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
    @ScaledMetric(relativeTo: .largeTitle) private var characterSize = 64.0
    @ScaledMetric(relativeTo: .title) private var partSize = 28.0
    @ScaledMetric(relativeTo: .title) private var partColumn = 44.0
    @State private var summaries: (word: String, lines: [Unicode.Scalar: String])?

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
    }

    private func breakdownList(_ breakdowns: [CharacterBreakdown], showsSummaries: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let first = selection.definition?.glosses.first {
                muted(first).lineLimit(2)
            }
            ForEach(Array(breakdowns.enumerated()), id: \.offset) { index, breakdown in
                if index > 0 { Divider().overlay(colors.divider).padding(.top, 20) }
                character(breakdown, summary: showsSummaries ? summary(for: breakdown.character) : nil)
                    .padding(.top, 16)
            }
        }
    }

    private func character(_ breakdown: CharacterBreakdown, summary: String?) -> some View {
        let font = typeface.uiFont(size: partSize) as CTFont
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(breakdown.character.text)
                    .font(typeface.font(size: characterSize))
                    .foregroundStyle(colors.text)
                    .accessibilityAddTraits(.isHeader)
                if let summary { muted(summary).lineLimit(2) }
            }
            .accessibilityElement(children: .combine)
            if let radical = breakdown.radical {
                heading(ComponentsText.radical)
                    .padding(.top, 14)
                row(glyph: GlyphCoverage.display(radical.scalar, in: font), gloss: radical.gloss, missing: ComponentsText.noGloss,
                    role: ComponentsText.radical)
                    .padding(.top, 8)
            }
            switch breakdown.content {
            case .components(let components):
                heading(ComponentsText.components)
                    .padding(.top, 18)
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(components.enumerated()), id: \.offset) { _, component in
                        self.component(component, font: font)
                    }
                }
                .padding(.top, 8)
            case .breakdownUnavailable, .unavailable:
                if let message = breakdown.content.message { muted(message).padding(.top, 14) }
            }
            ForEach(Array(breakdown.notes.enumerated()), id: \.offset) { _, note in
                muted(note.text).padding(.top, 12)
            }
        }
    }

    @ViewBuilder private func component(_ component: CharacterBreakdown.Component, font: CTFont) -> some View {
        switch component.part {
        case .unknown:
            row(glyph: Part.unknownText, gloss: nil, missing: ComponentsText.unknownPart, role: "Unknown component")
        case .component(let scalar):
            row(glyph: GlyphCoverage.display(scalar, in: font), gloss: component.gloss, missing: ComponentsText.noGloss,
                role: "Component")
        }
    }

    /// The part large on the left, then its reading over its meaning, which wraps.
    private func row(glyph: String, gloss: Gloss?, missing: String, role: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(glyph)
                .font(typeface.font(size: partSize))
                .foregroundStyle(gloss == nil ? colors.muted : colors.text)
                .frame(minWidth: partColumn, alignment: .center)
            VStack(alignment: .leading, spacing: 2) {
                if let gloss {
                    if let reading = gloss.reading {
                        Text(reading)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(colors.text)
                    }
                    if let meaning = gloss.meaning {
                        Text(meaning)
                            .font(.callout)
                            .lineSpacing(2)
                            .foregroundStyle(colors.text)
                    }
                } else {
                    Text(missing)
                        .font(.subheadline)
                        .foregroundStyle(colors.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .textSelection(.enabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([role, glyph] + (gloss.map { [$0.reading, $0.meaning].compactMap(\.self) } ?? [missing]))
            .joined(separator: ", "))
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .textCase(.uppercase)
            .font(.caption.weight(.semibold))
            .tracking(0.8)
            .foregroundStyle(colors.muted)
            .accessibilityAddTraits(.isHeader)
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
}
