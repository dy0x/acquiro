import BibleKit
import SettingsKit
import SwiftUI

/// The reader: one horizontal pager over every page of the Bible, so a swipe or the
/// previous/next buttons cross book boundaries through each book's title page. Each
/// page scrolls vertically on its own; the nested scroll views keep the two directions
/// apart, which is what the Flutter `ChapterSwipe` recogniser does by hand.
struct ReaderView: View {
    let library: Library
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors
    @Environment(\.readerTypeface) private var typeface
    @ScaledMetric(relativeTo: .body) private var bookNameSize = 17.0
    @State private var picker: PassagePickerRequest?
    @State private var notice = ReaderNotice()

    var body: some View {
        @Bindable var model = model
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
            .scrollPosition(id: $model.page)
            .onAppear { if let page = model.page { proxy.scrollTo(page) } }
        }
        .readerBackground(colors)
        // Holding a word: the floating card, above the page but under the chapter buttons.
        // The chapter buttons take 56 pt: 44 pt buttons and 12 pt below them.
        .overlay { WordPeekLayer(lookup: model.lookup, bottomReserve: model.chromeVisible ? 56 : 0) }
        .overlay(alignment: .bottom) { ChapterButtons(sequence: library.sequence) }
        // Above the chapter buttons: 44 pt buttons, 12 pt below them, 8 pt clear.
        .overlay(alignment: .bottom) { ReaderNoticeBar().padding(.bottom, 64) }
        .environment(notice)
        .toolbarTitleDisplayMode(.inline)
        .toolbar { passageToolbar }
        .readerSettingsButton()
        .sheet(item: $picker) { PassagePicker(request: $0, library: library) }
        .definitionSheet(model.lookup)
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
            ChapterPage(chinese: library.chinese.chapter(reference)!,
                        english: model.english.flatMap { english in EnglishVersion(english.version).map { ($0, english.chapter(reference)) } })
        }
    }

    /// The location as two joined glass buttons, book then chapter, each opening the
    /// passage sheet its own way. A title page names its book itself, so the bar is empty there.
    @ToolbarContentBuilder private var passageToolbar: some ToolbarContent {
        if case .chapter(let reference) = model.page {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button {
                    showPicker(PassagePickerRequest(book: reference.book, chapter: reference.number, focusBooks: true))
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(reference.book.metadata.chineseName).font(typeface.font(size: bookNameSize)).fontWeight(.semibold)
                        Text(reference.book.metadata.englishName)
                            .font(.footnote)
                            .foregroundStyle(colors.muted)
                    }
                    .lineLimit(1)
                }
                .accessibilityLabel("Book, \(reference.book.metadata.chineseName), \(reference.book.metadata.englishName)")
                Button {
                    showPicker(PassagePickerRequest(book: reference.book, chapter: reference.number, focusBooks: false))
                } label: {
                    Text("\(reference.number)").fontWeight(.semibold).monospacedDigit()
                }
                .accessibilityLabel("Chapter \(reference.number)")
            }
        }
    }
}

/// Floating previous and next chapter buttons. They step one page, so they also reach
/// title pages and the neighbouring books, and slide away while the reader scrolls down.
private struct ChapterButtons: View {
    let sequence: ReadingSequence
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let previous = model.page.flatMap(sequence.page(before:))
        let next = model.page.flatMap(sequence.page(after:))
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
            withAnimation(.easeInOut(duration: 0.3)) { model.page = page }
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
