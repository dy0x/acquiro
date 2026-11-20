import ComponentsKit
import CoreText
import DictionaryKit
import SwiftUI
import UIKit

/// The Characters section: for each Han character of the selected word, its parts as
/// chips with the dictionary radical marked, then Flutter's notes. A chip opens the part's
/// standalone dictionary entry with Flutter's caution. Wording and decisions come from
/// `ComponentsKit`; this view only draws them.
struct CharactersSection: View {
    let selection: WordSelection
    let lookup: LookupModel
    @Environment(\.readerColors) private var colors
    @Environment(\.readerTypeface) private var typeface
    @ScaledMetric(relativeTo: .title) private var characterSize = 28.0
    @ScaledMetric(relativeTo: .body) private var chipSize = 18.0
    /// Each character's "reading · meaning" line, keyed by the word it was looked up for,
    /// so a lookup that lands after the reader moved on is never shown.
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
            // Flutter only reads the components file for a selection with Han in it.
            if CharactersContent.needsComponents(selection: selection.text) { lookup.loadComponents() }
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
            // The word's first meaning, as Flutter leads the section with it.
            if let entry = selection.entry,
               let first = WordDefinition(entry: entry, selectedText: selection.text, inBible: true).glosses.first {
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
        let font = typeface.uiFont(size: chipSize)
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
                muted(note.text(showingRadical: { Glyph.display($0, in: font) }))
            }
        }
    }

    @ViewBuilder private func chip(_ chip: CharacterBreakdown.Chip, font: UIFont) -> some View {
        switch chip.part {
        case .unknown:
            Text(Part.unknownText)
                .font(typeface.font(size: chipSize + 2))
                .foregroundStyle(colors.muted)
                .frame(minHeight: 44)
                .accessibilityLabel("Unknown component")
        case .component(let scalar):
            let glyph = Glyph.display(scalar, in: font)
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

    // MARK: Lookups

    private func summary(for character: HanCharacter) -> String? {
        guard let summaries, summaries.word == selection.text else { return nil }
        return summaries.lines[character.scalar]
    }

    /// Looks each character up once. Only a word of two or more Han characters shows the
    /// lines, as in Flutter, so a single character costs nothing.
    private func loadSummaries(for word: String) async {
        let characters = HanCharacter.selected(in: word)
        guard characters.count > 1 else { return }
        var lines: [Unicode.Scalar: String] = [:]
        for character in characters where lines[character.scalar] == nil {
            if let entry = await lookup.entry(for: character.text) { lines[character.scalar] = entry.characterSummary }
            if Task.isCancelled { return }
        }
        // Keyed by word: `summary(for:)` ignores lines for any word but the one shown.
        summaries = (word, lines)
    }

    /// Looks the part up, then opens its alert, unless the reader has moved to another word.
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

/// Whether the reader font, with its PingFang fallback and then the system's own cascade,
/// can draw a component. Some radicals and strokes in the source are in blocks no bundled
/// or system font covers; those show their code point instead of an empty box.
private enum Glyph {
    static func display(_ scalar: Unicode.Scalar, in font: UIFont) -> String {
        canDraw(scalar, in: font) ? String(scalar) : String(format: "U+%04X", scalar.value)
    }

    static func canDraw(_ scalar: Unicode.Scalar, in font: UIFont) -> Bool {
        let text = String(scalar)
        let units = Array(text.utf16)
        let used = CTFontCreateForString(font as CTFont, text as CFString, CFRange(location: 0, length: units.count))
        if (CTFontCopyPostScriptName(used) as String).contains("LastResort") { return false }
        var glyphs = [CGGlyph](repeating: 0, count: units.count)
        return CTFontGetGlyphsForCharacters(used, units, &glyphs, units.count) && glyphs.allSatisfy { $0 != 0 }
    }
}

/// Lays chips out in rows, wrapping to the next row when one will not fit, like Flutter's
/// `Wrap`. Each row is leading-aligned.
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
            // A chip wider than the row is shown on a row of its own, at the row's width.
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
