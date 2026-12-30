import BibleKit
import LibraryKit
import SearchKit
import SettingsKit
import SwiftUI

struct ChapterPage: View {
    let chinese: Chapter
    let english: EnglishBibles?

    var body: some View {
        let rows = english?.pairs(for: chinese) ?? chinese.verses.map { (verse: $0, line: nil as EnglishLine?) }
        let version = english.flatMap { EnglishVersion($0.chosen.version) }
        ReaderScrollPage(chinese: chinese, items: rows, verses: { [$0.verse.reference] }, horizontalPadding: 12) { row in
            VerseRow(verse: row.verse, englishVersion: version, english: row.line)
        }
    }
}

struct VerseRow: View {
    let verse: Verse
    let englishVersion: EnglishVersion?
    let english: EnglishLine?
    @Environment(\.readerColors) private var colors
    @Environment(\.readerSettings) private var settings
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var numberWidth = 28.0
    @State private var revealed = false

    var body: some View {
        let metrics = ReaderMetrics(dynamicTypeSize: dynamicTypeSize)
        let chineseSize = metrics.scaled(ChineseLine.basePointSize(settings.textSize))
        let lineHeight = ChineseLine.height(pointSize: chineseSize, showPinyin: settings.showPinyin)
        let parallel = settings.showEnglish && englishVersion != nil
        let englishMatches = englishMatches
        let showsEnglish = englishVersion != nil && (parallel || revealed || !englishMatches.isEmpty)
        let indent = numberWidth + 14
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                Text("\(verse.reference.number)")
                    .font(.system(size: metrics.scaled(11), weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(colors.verseNumber)
                    .frame(width: numberWidth, height: lineHeight, alignment: .trailing)
                    .overlay(alignment: .trailing) { SavedVerseMark(reference: verse.reference, numberSize: metrics.scaled(11)) }
                    .padding(.trailing, 14)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .contentShape(Rectangle())
                    .verseMenu(verse)
                LookupVerseText(verse: verse, pointSize: chineseSize, lineHeight: lineHeight, plainTap: toggleEnglish)
                if parallel { tag(verse.reference.chapter.book.chineseTextTag, height: lineHeight).padding(.leading, 14) }
            }
            .fixedSize(horizontal: false, vertical: true)
            if showsEnglish {
                HStack(alignment: .top, spacing: 8) {
                    englishText(metrics: metrics, parallel: parallel, matches: englishMatches)
                    if let englishVersion, let name = englishVersion.tag(for: english, underEveryVerse: settings.showEnglish) {
                        tag(name, height: nil, isFallback: english?.isFallback == true)
                    }
                }
                .contentShape(Rectangle())
                .verseMenu(verse)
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
            guard !model.lookup.session.dismiss() else { return }
            toggleEnglish()
        }
        .verseAccessibilityActions(verse)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(model.savedVerses.isSaved(LibraryReference(verse.reference))
            ? "Verse \(verse.reference.number), saved" : "Verse \(verse.reference.number)")
        .accessibilityValue(showsEnglish ? "\(verse.text). \(englishSpeechLabel): \(englishLine)" : verse.text)
        .accessibilityAddTraits(togglesEnglish ? .isButton : [])
        .accessibilityHint(togglesEnglish ? revealed ? "Hides the English" : "Shows the English" : "")
        .accessibilityIdentifier("verse.\(verse.reference.number)")
    }

    private var englishMatches: [Range<Int>] {
        guard let english, !english.isFallback, !english.isRenumbered, let verse = english.verses.first else { return [] }
        return model.reader?.searchScope?.ranges(in: verse.text, of: verse.reference) ?? []
    }

    private var togglesEnglish: Bool { englishVersion != nil && !settings.showEnglish && englishMatches.isEmpty }

    private var englishLine: String {
        englishVersion?.lineText(english, underEveryVerse: settings.showEnglish) ?? ""
    }

    private var englishSpeechLabel: String {
        english?.isFallback == true ? "English, \(english?.tag ?? "")" : "English"
    }

    private func toggleEnglish() {
        guard togglesEnglish else { return }
        withAnimation(.easeOut(duration: 0.22)) { revealed.toggle() }
    }

    private func englishText(metrics: ReaderMetrics, parallel: Bool, matches: [Range<Int>]) -> some View {
        let size = metrics.scaled(settings.englishTextSize.points)
        return Text(AttributedString(englishLine, highlighting: matches, with: colors.searchHighlight))
            .font(.system(size: size))
            .lineSpacing(size * 0.4)
            .foregroundStyle(parallel ? colors.text : colors.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tag(_ name: String, height: CGFloat?, isFallback: Bool = false) -> some View {
        Text(name)
            .font(.caption2)
            .italic(isFallback)
            .tracking(0.3)
            .foregroundStyle(colors.muted)
            .frame(height: height)
            .accessibilityHidden(true)
    }
}
