import BibleKit
import LibraryKit
import ReaderKit
import SearchKit
import SettingsKit
import SwiftUI

struct ReaderView: View {
    let library: Library
    @Environment(AppModel.self) private var model
    @Environment(ReadingContexts.self) private var contexts
    @Environment(\.readerColors) private var colors
    @Environment(\.readerTypeface) private var typeface
    @ScaledMetric(relativeTo: .body) private var bookNameSize = 17.0
    @State private var picker: PassagePickerRequest?
    /// The pager's width, which the open definition panel narrows; nil until it is first measured.
    @State private var pageWidth: CGFloat?

    private var toolbarVisible: Bool { model.reader?.toolbarVisible ?? true }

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
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
            .onAppear { if let page = contexts.page { proxy.scrollTo(page) } }
            .opacity(model.readerFaded ? 0 : 1)
        }
        .readerBackground(colors)
        .overlay(alignment: .bottom) { ChapterButtons(sequence: library.sequence) }
        .overlay(alignment: .bottom) {
            Group {
                if let undo = contexts.undo { StudyTabsUndoBar(notice: undo) } else { ReaderNoticeBar() }
            }
            .padding(.bottom, 64)
            .animation(.easeOut(duration: 0.22), value: contexts.undo)
        }
        .safeAreaBar(edge: .top) {
            if contexts.showsStrip {
                StudyTabsStrip(library: library)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.25), value: contexts.showsStrip)
        .transcriptColumn()
        // Over the column too, so a hold on a transcript word places its card on screen.
        .overlay { WordPeekLayer(lookup: model.lookup, bottomReserve: toolbarVisible ? 56 : 0) }
        .environment(model.readerNotice)
        .toolbarTitleDisplayMode(.inline)
        .toolbar { passageToolbar }
        .readerSettingsButton()
        .sheet(item: $picker) { PassagePicker(request: $0, library: library) }
        .definitionSheet(model.lookup, host: .reader)
    }

    private var pagerPage: Binding<ReaderPage?> {
        Binding { contexts.page } set: { page in
            if let page { contexts.turnPage(to: page) }
        }
    }

    private func showPicker(_ request: PassagePickerRequest) {
        model.lookup.session.dismiss { picker = request }
    }

    @ViewBuilder private func content(for page: ReaderPage) -> some View {
        switch page {
        case .title(let book):
            TitlePage(book: book, chapterCount: library.chinese.book(book).chapterCount) {
                showPicker(PassagePickerRequest(book: book, chapter: nil, focusBooks: false))
            }
        case .chapter(let reference):
            let chinese = library.chinese.chapter(reference)!
            let mode = model.reader?.layout(for: chinese, preferred: model.settings.readingMode) ?? .verse
            ChapterContent(chinese: chinese, mode: mode, english: model.reader?.englishBibles, availableWidth: pageWidth)
        }
    }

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
                .dynamicTypeSize(...DynamicTypeSize.large)
                .padding(.horizontal, 6)
            }
        }
    }

    @ScaledMetric(relativeTo: .body) private var chapterDividerHeight = 18.0
    @ScaledMetric(relativeTo: .body) private var chapterDividerDrop = 4.0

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

private struct ChapterButtons: View {
    let sequence: ReadingSequence
    @Environment(AppModel.self) private var model
    @Environment(ReadingContexts.self) private var contexts
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var toolbarVisible: Bool { model.reader?.toolbarVisible ?? true }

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
        .opacity(toolbarVisible ? 1 : 0)
        .offset(y: toolbarVisible || reduceMotion ? 0 : 96)
        .allowsHitTesting(toolbarVisible)
        .animation(.easeOut(duration: 0.22), value: toolbarVisible)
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

/// A chapter laid out for the width the reader has. It sits inside the definition presenter and
/// follows its answer for the window, so the reader and the definition agree on regular or compact
/// width; the arrangement and caps come from the narrower width the open panel leaves.
private struct ChapterContent: View {
    let chinese: Chapter
    let mode: ReadingMode
    let english: EnglishBibles?
    let availableWidth: CGFloat?
    @Environment(\.definitionPresentation) private var definition
    @Environment(\.readerSettings) private var settings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = layout
        let cap = layout.rowCap.map { CGFloat($0) }
        if mode == .paragraph {
            ParagraphPage(chinese: chinese, rowCap: cap)
        } else {
            ChapterPage(chinese: chinese, english: english, verses: layout.verses,
                        englishFirst: layout.textColumns.first == .english, rowCap: cap)
        }
    }

    private var layout: ReaderLayout {
        let base = ChineseLine.basePointSize(settings.textSize)
        let fontScale = ReaderMetrics(dynamicTypeSize: dynamicTypeSize).scaled(base) / base
        return ReaderLayout(definition: definition, availableWidth: availableWidth.map(Double.init), mode: mode,
                            showEnglish: settings.showEnglish && english != nil, textSize: settings.textSize,
                            fontScale: fontScale, verseOrder: settings.verseOrder)
    }
}
