import BibleKit
import LibraryKit
import SearchKit
import SettingsKit
import SwiftUI

/// The reader: one horizontal pager over every page of the Bible, so a swipe or the
/// previous/next buttons cross book boundaries through each book's title page. Each
/// page scrolls vertically on its own; the nested scroll views keep the two directions
/// apart, which is what the Flutter `ChapterSwipe` recogniser does by hand.
struct ReaderView: View {
    let library: Library
    @Environment(AppModel.self) private var model
    @Environment(ReadingContexts.self) private var contexts
    @Environment(\.readerColors) private var colors
    @Environment(\.readerTypeface) private var typeface
    @ScaledMetric(relativeTo: .body) private var bookNameSize = 17.0
    @State private var picker: PassagePickerRequest?
    @State private var notice = ReaderNotice()

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(library.sequence.pages, id: \.self) { page in
                        content(for: page)
                            .containerRelativeFrame(.horizontal)
                            .id(page)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .scrollPosition(id: pagerPage)
            .onAppear { if let page = contexts.page { proxy.scrollTo(page) } }
            // Switching between Reading and tabs crossfades rather than paging across the Bible.
            .opacity(model.readerFaded ? 0 : 1)
        }
        .readerBackground(colors)
        // Holding a word: the floating card, above the page but under the chapter buttons.
        // The chapter buttons take 56 pt: 44 pt buttons and 12 pt below them. Inside the
        // tab strip's safe area, so the card never lands under the chips.
        .overlay { WordPeekLayer(lookup: model.lookup, bottomReserve: model.chromeVisible ? 56 : 0) }
        .overlay(alignment: .bottom) { ChapterButtons(sequence: library.sequence) }
        // Above the chapter buttons: 44 pt buttons, 12 pt below them, 8 pt clear. A tab's
        // Undo takes the notice's place while it lasts.
        .overlay(alignment: .bottom) {
            Group {
                if let undo = contexts.undo { StudyTabsUndoBar(notice: undo) } else { ReaderNoticeBar() }
            }
            .padding(.bottom, 64)
            .animation(.easeOut(duration: 0.22), value: contexts.undo)
        }
        // Study tabs, under the navigation bar; text scrolls under them with the scroll edge
        // effect. Only while a tab is pinned, and through the undo window after the last closes.
        .safeAreaBar(edge: .top) {
            if contexts.showsStrip {
                StudyTabsStrip(library: library)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.25), value: contexts.showsStrip)
        .environment(notice)
        .toolbarTitleDisplayMode(.inline)
        .toolbar { passageToolbar }
        .readerSettingsButton()
        .sheet(item: $picker) { PassagePicker(request: $0, library: library) }
        .definitionSheet(model.lookup)
    }

    /// A pager with no position has not turned to another page.
    private var pagerPage: Binding<ReaderPage?> {
        Binding { contexts.page } set: { page in
            if let page { contexts.turnPage(to: page) }
        }
    }

    /// One sheet at a time: an open definition closes before the passage sheet rises.
    private func showPicker(_ request: PassagePickerRequest) {
        model.lookup.dismiss { picker = request }
    }

    @ViewBuilder private func content(for page: ReaderPage) -> some View {
        switch page {
        case .title(let book):
            TitlePage(book: book, chapterCount: library.chinese.book(book).chapterCount) {
                showPicker(PassagePickerRequest(book: book, chapter: nil, focusBooks: false))
            }
        case .chapter(let reference):
            let chinese = library.chinese.chapter(reference)!
            if model.settings.readingMode == .paragraph && !searchMatchesOnlyEnglish(in: chinese) {
                ParagraphPage(chinese: chinese)
            } else {
                ChapterPage(chinese: chinese, english: model.englishBibles)
            }
        }
    }

    /// Whether the search result opened in this chapter matched its English but not its
    /// Chinese. The paragraph layout has no English, so that chapter opens in the verse
    /// layout to show the match, as in Flutter.
    private func searchMatchesOnlyEnglish(in chapter: Chapter) -> Bool {
        guard let scope = model.searchScope, scope.verse.chapter == chapter.reference,
              let verse = chapter.verses.first(where: { $0.reference == scope.verse }) else { return false }
        return scope.ranges(in: verse.text, of: verse.reference).isEmpty
    }

    /// The location as one glass capsule split into two buttons, book then chapter, each
    /// opening the passage sheet its own way. A hairline between the halves shows that they
    /// are separate buttons. One baseline runs through the whole capsule.
    /// A title page names its book itself, so the bar is empty there.
    @ToolbarContentBuilder private var passageToolbar: some ToolbarContent {
        if case .chapter(let reference) = contexts.page {
            let dividerDrop = chapterDividerDrop
            ToolbarItem(placement: .topBarLeading) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    passageButton(trailingPadding: 10) {
                        showPicker(PassagePickerRequest(book: reference.book, chapter: reference.number, focusBooks: true))
                    } label: {
                        Text(reference.book.metadata.chineseName)
                            .font(typeface.font(size: bookNameSize))
                            .fontWeight(.semibold)
                        Text(reference.book.metadata.englishName)
                            .font(.footnote)
                            .foregroundStyle(colors.muted)
                    }
                    .accessibilityLabel("Book, \(reference.book.metadata.chineseName), \(reference.book.metadata.englishName)")
                    Rectangle()
                        .fill(colors.muted.opacity(0.35))
                        .frame(width: 1, height: chapterDividerHeight)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - dividerDrop }
                        .accessibilityHidden(true)
                    passageButton(leadingPadding: 10) {
                        showPicker(PassagePickerRequest(book: reference.book, chapter: reference.number, focusBooks: false))
                    } label: {
                        Text("\(reference.number)")
                            .font(typeface.font(size: bookNameSize))
                            .fontWeight(.semibold)
                            .monospacedDigit()
                    }
                    .accessibilityLabel("Chapter \(reference.number)")
                }
                .lineLimit(1)
                // A custom toolbar item is offered almost no width; without this the text
                // shrinks to nothing.
                .fixedSize()
                // Fixed width cannot truncate, so cap the text size where the longest book,
                // 帖撒罗尼迦前书 1 Thessalonians, still clears the settings button on a 375 pt iPhone.
                .dynamicTypeSize(...DynamicTypeSize.large)
                .padding(.horizontal, 6)
            }
        }
    }

    @ScaledMetric(relativeTo: .body) private var chapterDividerHeight = 18.0
    /// How far the hairline reaches below the text baseline, so it sits centred on the glyphs.
    @ScaledMetric(relativeTo: .body) private var chapterDividerDrop = 4.0

    /// One half of the passage capsule, with a full-height hit area. Plain style, because the
    /// toolbar's glass is the shared surface.
    private func passageButton<Label: View>(
        leadingPadding: CGFloat = 6,
        trailingPadding: CGFloat = 6,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 6) { label() }
                .foregroundStyle(.tint)
                .padding(.leading, leadingPadding)
                .padding(.trailing, trailingPadding)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Floating previous and next chapter buttons. They step one page, so they also reach
/// title pages and the neighbouring books, and slide away while the reader scrolls down.
private struct ChapterButtons: View {
    let sequence: ReadingSequence
    @Environment(AppModel.self) private var model
    @Environment(ReadingContexts.self) private var contexts
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let previous = contexts.page.flatMap(sequence.page(before:))
        let next = contexts.page.flatMap(sequence.page(after:))
        HStack {
            button("chevron.left", "Previous chapter", to: previous)
            Spacer()
            button("chevron.right", "Next chapter", to: next)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .opacity(model.chromeVisible ? 1 : 0)
        .offset(y: model.chromeVisible || reduceMotion ? 0 : 96)
        .allowsHitTesting(model.chromeVisible)
        .animation(.easeOut(duration: 0.22), value: model.chromeVisible)
    }

    private func button(_ symbol: String, _ label: String, to page: ReaderPage?) -> some View {
        Button {
            guard let page else { return }
            withAnimation(.easeInOut(duration: 0.3)) { contexts.turnPage(to: page) }
        } label: {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .disabled(page == nil)
        .accessibilityLabel(label)
    }
}
