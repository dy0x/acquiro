import BibleKit
import LibraryKit
import SearchKit
import SettingsKit
import SwiftUI

struct ChapterPage: View {
    let chinese: Chapter
    let english: EnglishBibles?
    @Environment(AppModel.self) private var model
    @Environment(ReadingContexts.self) private var contexts
    @State private var frames = VerseFrames()
    @State private var marker: ReadingContexts.Target?

    private var isCurrent: Bool { contexts.page == .chapter(chinese.reference) }

    var body: some View {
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
                .coordinateSpace(.named(VerseFrames.space))
            }
            .environment(\.lookupChapter, chinese)
            .contentMargins(.bottom, model.lookup.isPresented ? 76 + 360 : 76, for: .scrollContent)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { old, new in
                model.readerScrolled(by: new - old, offset: new)
                frames.top = new
                reportScroll()
            }
            .onChange(of: isCurrent) { _, current in
                if current { reportScroll() }
            }
            .onChange(of: model.lookup.reveal) { _, request in
                guard let request, request.verse.chapter == chinese.reference else { return }
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(request.verse.number, anchor: UnitPoint(x: 0.5, y: 0.15)) }
            }
            .task(id: contexts.target) {
                guard let target = contexts.target, target.verse.chapter == chinese.reference, !Task.isCancelled else { return }
                proxy.scrollTo(target.verse.number, anchor: .top)
                if target.fraction > 0.01 {
                    marker = target
                    defer { if marker == target { marker = nil } }
                    do { try await Task.sleep(for: .milliseconds(60)) } catch { return }
                    proxy.scrollTo(AnchorMarker.id, anchor: .top)
                }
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

final class VerseFrames {
    static let space = "chapterContent"
    var rows: [Int: CGRect] = [:]
    var top: CGFloat = 0

    func anchor() -> (verse: Int, fraction: Double)? {
        let ordered = rows.sorted { $0.key < $1.key }
        guard let row = ordered.first(where: { $0.value.maxY > top + 0.5 }) ?? ordered.last else { return nil }
        let height = max(row.value.height, 1)
        let fraction = min(0.99, max(0, (top - row.value.minY) / height))
        return (row.key, (fraction * 100).rounded() / 100)
    }
}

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
        let chineseSize = metrics.scaled(settings.textSize.points * 1.1)
        let lineHeight = chineseSize * (settings.showPinyin ? 2.8 : 1.9)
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
                if parallel { tag("和合本", height: lineHeight).padding(.leading, 14) }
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

    private var englishMatches: [Range<Int>] {
        guard let english, !english.isFallback else { return [] }
        return model.searchScope?.ranges(in: english.verse.text, of: english.verse.reference) ?? []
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
