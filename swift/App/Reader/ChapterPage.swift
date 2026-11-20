import BibleKit
import LibraryKit
import SearchKit
import SettingsKit
import SwiftUI

/// One chapter in verse mode: a vertical list of verses, Chinese with English alongside.
/// Paragraph mode will be a sibling of this view chosen by `ReaderSettings.readingMode`.
struct ChapterPage: View {
    let chinese: Chapter
    let english: Chapter?
    @Environment(AppModel.self) private var model

    var body: some View {
        let englishVerses = Dictionary(uniqueKeysWithValues: (english?.verses ?? []).map { ($0.reference.number, $0) })
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(chinese.verses, id: \.reference.number) { verse in
                        VerseRow(verse: verse, english: englishVerses[verse.reference.number])
                            .id(verse.reference.number)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }
            .environment(\.lookupChapter, chinese)
            // Room for the floating chapter buttons below the last verse, and with a
            // definition open, room to lift the last verses clear of the sheet.
            .contentMargins(.bottom, model.lookup.isPresented ? 76 + 360 : 76, for: .scrollContent)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { old, new in
                model.readerScrolled(by: new - old, offset: new)
            }
            .onChange(of: model.lookup.reveal) { _, request in
                guard let request, request.verse.chapter == chinese.reference else { return }
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(request.verse.number, anchor: UnitPoint(x: 0.5, y: 0.15)) }
            }
            .task(id: model.focusVerse) {
                guard let focus = model.focusVerse, focus.chapter == chinese.reference else { return }
                proxy.scrollTo(focus.number, anchor: .top)
                model.focusVerse = nil
            }
        }
    }
}

/// A verse: its number, the Chinese text and, when asked for, the English beneath.
/// With Show English off, tapping the verse reveals or hides its English, as in Flutter;
/// with it on, every verse shows English and both lines carry their version tag.
struct VerseRow: View {
    let verse: Verse
    let english: Verse?
    @Environment(\.readerColors) private var colors
    @Environment(\.readerSettings) private var settings
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var numberWidth = 28.0
    @State private var revealed = false

    var body: some View {
        let metrics = ReaderMetrics(dynamicTypeSize: dynamicTypeSize)
        // CUV is set 10% larger than the size setting, as in the Flutter reader.
        let chineseSize = metrics.scaled(settings.textSize.points * 1.1)
        // Pinyin sits in a taller line above the characters, as Flutter's `height: 2.8`.
        let lineHeight = chineseSize * (settings.showPinyin ? 2.8 : 1.9)
        let parallel = settings.showEnglish
        let englishMatches = englishMatches
        let showsEnglish = parallel || revealed || !englishMatches.isEmpty
        let indent = numberWidth + 14
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                Text("\(verse.reference.number)")
                    .font(.system(size: metrics.scaled(11), weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(colors.verseNumber)
                    .frame(width: numberWidth, height: lineHeight, alignment: .trailing)
                    .overlay(alignment: .trailing) { SavedVerseMark(reference: verse.reference, numberSize: metrics.scaled(11)) }
                LookupVerseText(verse: verse, pointSize: chineseSize, lineHeight: lineHeight, plainTap: toggleEnglish)
                if parallel { tag("和合本", height: lineHeight) }
            }
            if showsEnglish {
                HStack(alignment: .top, spacing: 8) {
                    englishText(metrics: metrics, parallel: parallel, matches: englishMatches)
                    if parallel { tag("BSB", height: nil) }
                }
                .padding(.leading, indent)
                .padding(.top, 2)
                .padding(.bottom, 8)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .onTapGesture {
            // With a definition open, a tap beside the text closes it instead.
            guard !model.lookup.dismissIfPresented() else { return }
            toggleEnglish()
        }
        .verseActions(verse)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(model.savedVerses.isSaved(LibraryReference(verse.reference))
            ? "Verse \(verse.reference.number), saved" : "Verse \(verse.reference.number)")
        .accessibilityValue(showsEnglish && english != nil ? "\(verse.text). English: \(english?.text ?? "")" : verse.text)
        .accessibilityAddTraits(togglesEnglish ? .isButton : [])
        .accessibilityHint(togglesEnglish ? revealed ? "Hides the English" : "Shows the English" : "")
    }

    /// English that matched the search opened here shows, highlighted, as in Flutter.
    private var englishMatches: [Range<Int>] {
        english.flatMap { model.searchScope?.ranges(in: $0.text, of: $0.reference) } ?? []
    }

    /// A tap reveals or hides the English only when nothing else holds it on screen.
    private var togglesEnglish: Bool { !settings.showEnglish && englishMatches.isEmpty }

    private func toggleEnglish() {
        guard togglesEnglish, english != nil else { return }
        withAnimation(.easeOut(duration: 0.22)) { revealed.toggle() }
    }

    private func englishText(metrics: ReaderMetrics, parallel: Bool, matches: [Range<Int>]) -> some View {
        let size = metrics.scaled(settings.englishTextSize.points)
        return Text(AttributedString(english?.text ?? "Verse unavailable.", highlighting: matches, with: colors.searchHighlight))
            .font(.system(size: size))
            .lineSpacing(size * 0.4)
            .foregroundStyle(parallel ? colors.text : colors.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tag(_ name: String, height: CGFloat?) -> some View {
        Text(name)
            .font(.caption2)
            .tracking(0.3)
            .foregroundStyle(colors.muted)
            .frame(height: height)
            .accessibilityHidden(true)
    }
}
