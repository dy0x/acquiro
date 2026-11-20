import BibleKit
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
            // Room for the floating chapter buttons below the last verse.
            .contentMargins(.bottom, 76, for: .scrollContent)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { old, new in
                model.readerScrolled(by: new - old, offset: new)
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
    @Environment(\.readerTypeface) private var typeface
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var numberWidth = 28.0
    @State private var revealed = false

    var body: some View {
        let metrics = ReaderMetrics(dynamicTypeSize: dynamicTypeSize)
        // CUV is set 10% larger than the size setting, as in the Flutter reader.
        let chineseSize = metrics.scaled(settings.textSize.points * 1.1)
        let lineHeight = chineseSize * 1.9
        let parallel = settings.showEnglish
        let indent = numberWidth + 14
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                Text("\(verse.reference.number)")
                    .font(.system(size: metrics.scaled(11), weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(colors.verseNumber)
                    .frame(width: numberWidth, height: lineHeight, alignment: .trailing)
                ChineseVerseText(text: verse.text, pointSize: chineseSize, lineHeight: lineHeight, color: colors.uiText, typeface: typeface)
                if parallel { tag("和合本", height: lineHeight) }
            }
            if parallel || revealed {
                HStack(alignment: .top, spacing: 8) {
                    englishText(metrics: metrics, parallel: parallel)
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
            guard !parallel, english != nil else { return }
            withAnimation(.easeOut(duration: 0.22)) { revealed.toggle() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Verse \(verse.reference.number)")
        .accessibilityValue((parallel || revealed) && english != nil ? "\(verse.text). English: \(english?.text ?? "")" : verse.text)
        .accessibilityAddTraits(parallel ? [] : .isButton)
        .accessibilityHint(parallel ? "" : revealed ? "Hides the English" : "Shows the English")
    }

    private func englishText(metrics: ReaderMetrics, parallel: Bool) -> some View {
        let size = metrics.scaled(settings.englishTextSize.points)
        return Text(english?.text ?? "Verse unavailable.")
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
