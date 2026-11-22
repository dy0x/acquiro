import BibleKit
import LibraryKit
import SearchKit
import SettingsKit
import SwiftUI

/// One chapter in verse mode: a vertical list of verses, Chinese with English alongside.
/// `ParagraphPage` is the paragraph layout's sibling, chosen by `ReaderSettings.readingMode`.
struct ChapterPage: View {
    let chinese: Chapter
    /// The English shown: the chosen version, with the KJV behind it for verses it leaves out.
    /// Nil while no English text is loaded.
    let english: EnglishBibles?
    @Environment(AppModel.self) private var model
    @Environment(ReadingContexts.self) private var contexts
    /// Each verse row's frame in the scroll content, for the top verse and its fraction.
    @State private var frames = VerseFrames()
    /// The verse and fraction a restore is scrolling to; its row carries the marker.
    @State private var marker: ReadingContexts.Target?

    private var isCurrent: Bool { contexts.page == .chapter(chinese.reference) }

    var body: some View {
        // Verses pair by number, as in Flutter: the Chinese verses set the list.
        let rows = english?.pairs(for: chinese) ?? chinese.verses.map { (verse: $0, line: nil as EnglishLine?) }
        let version = english.flatMap { EnglishVersion($0.chosen.version) }
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(rows, id: \.verse.reference.number) { row in
                        let number = row.verse.reference.number
                        VerseRow(verse: row.verse, englishVersion: version, english: row.line)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(VerseFrames.space)) } action: { frames.rows[number] = $0 }
                            .overlay {
                                if let marker, marker.verse.number == number { AnchorMarker(fraction: marker.fraction) }
                            }
                            .id(number)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                // Frames in the content's own space do not change while it scrolls.
                .coordinateSpace(.named(VerseFrames.space))
            }
            .environment(\.lookupChapter, chinese)
            // Room for the floating chapter buttons below the last verse, and with a
            // definition open, room to lift the last verses clear of the sheet.
            .contentMargins(.bottom, model.lookup.isPresented ? 76 + 360 : 76, for: .scrollContent)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { old, new in
                model.readerScrolled(by: new - old, offset: new)
                frames.top = new
                reportScroll()
            }
            // A page kept from earlier may come back scrolled; its context is wherever it shows.
            .onChange(of: isCurrent) { _, current in
                if current { reportScroll() }
            }
            .onChange(of: model.lookup.reveal) { _, request in
                guard let request, request.verse.chapter == chinese.reference else { return }
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(request.verse.number, anchor: UnitPoint(x: 0.5, y: 0.15)) }
            }
            // A cancelled restore never reports arrival: the target stays until a page showing
            // it runs this again, so it is always reached.
            .task(id: contexts.target) {
                guard let target = contexts.target, target.verse.chapter == chinese.reference, !Task.isCancelled else { return }
                proxy.scrollTo(target.verse.number, anchor: .top)
                // The fraction: once the row is laid out, put the marker at that depth in it
                // at the top edge. Coordinate-free, so insets and the tab strip need no maths.
                if target.fraction > 0.01 {
                    marker = target
                    defer { if marker == target { marker = nil } }
                    do { try await Task.sleep(for: .milliseconds(60)) } catch { return }
                    proxy.scrollTo(AnchorMarker.id, anchor: .top)
                }
                // The scroll takes effect on the next frame; what it passes over is not reading.
                try? await Task.sleep(for: .milliseconds(60))
                guard !Task.isCancelled else { return }
                contexts.arrived(at: target)
            }
        }
    }
}

extension ChapterPage {
    private func reportScroll() {
        guard let (number, fraction) = frames.anchor(),
              let verse = chinese.verses.first(where: { $0.reference.number == number }) else { return }
        contexts.reportScroll(topRow: [verse.reference], fraction: fraction)
    }
}

/// Verse rows' frames in the chapter's scroll content, and the visible top edge in the same
/// space. A plain class, not observed: it changes every frame while scrolling.
final class VerseFrames {
    static let space = "chapterContent"
    var rows: [Int: CGRect] = [:]
    var top: CGFloat = 0

    /// The first verse whose bottom is below the top edge, and the fraction of it above the edge.
    func anchor() -> (verse: Int, fraction: Double)? {
        let ordered = rows.sorted { $0.key < $1.key }
        guard let row = ordered.first(where: { $0.value.maxY > top + 0.5 }) ?? ordered.last else { return nil }
        let height = max(row.value.height, 1)
        let fraction = min(0.99, max(0, (top - row.value.minY) / height))
        // Two decimals are finer than a line of text and keep the stored value tidy.
        return (row.key, (fraction * 100).rounded() / 100)
    }
}

/// A one-point line at `fraction` of the row's height, for `scrollTo` to put at the top edge.
private struct AnchorMarker: View {
    static let id = "studyTabs.anchorMarker"
    let fraction: Double

    var body: some View {
        GeometryReader { proxy in
            Color.clear
                .frame(width: 1, height: 1)
                .id(Self.id)
                .position(x: 0.5, y: proxy.size.height * fraction + 0.5)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A verse: its number, the Chinese text and, when asked for, the English beneath.
/// With Show English off, tapping the verse reveals or hides its English, as in Flutter;
/// with it on, every verse shows English and both lines carry their version tag.
/// Holding the number's column or the English gives the verse menu; holding a Chinese
/// word shows its card (see `LookupVerseText`).
struct VerseRow: View {
    let verse: Verse
    /// The English version shown, or nil when there is no English to show yet.
    let englishVersion: EnglishVersion?
    /// This verse in that version, or in the KJV when that version lacks it (the line says
    /// which); nil when neither has it.
    let english: EnglishLine?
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
        let parallel = settings.showEnglish && englishVersion != nil
        let englishMatches = englishMatches
        let showsEnglish = englishVersion != nil && (parallel || revealed || !englishMatches.isEmpty)
        let indent = numberWidth + 14
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                // The number's column, the full height of the Chinese text with the gap
                // after it, is where a hold gives the verse menu, as Flutter's verse number
                // and side strips do. Holding the Chinese text itself is for words.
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
                if parallel { tag("和合本", height: lineHeight).padding(.leading, 14) }
            }
            // Lets the number's column stretch to the text's height.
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
            // With a definition open, a tap beside the text closes it instead.
            guard !model.lookup.dismissIfPresented() else { return }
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

    /// English that matched the search opened here shows, highlighted, as in Flutter. Only the
    /// chosen version's own text can match: search covers that version alone, so a KJV line
    /// filled in for a verse the BSB lacks is never marked or opened by a BSB search.
    private var englishMatches: [Range<Int>] {
        guard let english, !english.isFallback else { return [] }
        return model.searchScope?.ranges(in: english.verse.text, of: english.verse.reference) ?? []
    }

    /// A tap reveals or hides the English only when nothing else holds it on screen.
    /// As in Flutter, a verse the English version lacks still reveals a line saying so.
    private var togglesEnglish: Bool { englishVersion != nil && !settings.showEnglish && englishMatches.isEmpty }

    /// The English text, or Flutter's line for a verse this version lacks.
    private var englishLine: String {
        englishVersion?.lineText(english, underEveryVerse: settings.showEnglish) ?? ""
    }

    /// What VoiceOver calls the English line; a filled-in verse names the KJV it came from.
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

    /// A filled-in verse's tag is italic, the only sign beside its name that it is not the chosen version.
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
