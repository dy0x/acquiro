import BibleKit
import LibraryKit
import SwiftUI

/// What the reader asked the picker to show: the book list, or one book opened.
struct PassagePickerRequest: Identifiable {
    let book: BookID
    /// The chapter to mark as current; nil opens the book without marking one (title pages).
    let chapter: Int?
    /// The book button lists books with the current one in view; the chapter button opens it.
    let focusBooks: Bool
    var id: String { "\(book.rawValue)-\(chapter ?? 0)-\(focusBooks)" }
}

/// The reader's passage sheet: a searchable book list whose rows open into chapter grids,
/// following the Flutter passage picker.
struct PassagePicker: View {
    let request: PassagePickerRequest
    let library: Library
    @Environment(ReadingContexts.self) private var contexts
    @Environment(\.dismiss) private var dismiss
    @Environment(\.readerColors) private var colors
    @Environment(\.readerTypeface) private var typeface
    @ScaledMetric(relativeTo: .title3) private var bookNameSize = 20.0
    @State private var query = ""
    @State private var expanded: BookID?

    init(request: PassagePickerRequest, library: Library) {
        self.request = request
        self.library = library
        _expanded = State(initialValue: request.focusBooks ? nil : request.book)
    }

    private var books: [BookID] { BookID.allCases.filter { $0.matches(search: query) } }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    ForEach([CanonGroup.oldTestament, .newTestament], id: \.self) { group in
                        let members = books.filter { $0.metadata.group == group }
                        if !members.isEmpty {
                            Section(group == .oldTestament ? "Old Testament" : "New Testament") {
                                ForEach(members, id: \.self) { book in row(book) }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.immediately)
                .overlay {
                    if books.isEmpty {
                        ContentUnavailableView("No books found", systemImage: "magnifyingglass",
                                               description: Text("Try another name or abbreviation."))
                    }
                }
                .onAppear {
                    proxy.scrollTo(request.book, anchor: request.focusBooks ? UnitPoint(x: 0.5, y: 0.3) : .top)
                    // A late chapter (Psalm 119) can sit below the fold.
                    if !request.focusBooks, let chapter = request.chapter {
                        proxy.scrollTo(ChapterChooser.id(request.book, chapter))
                    }
                }
                .onChange(of: expanded) { _, book in
                    guard let book else { return }
                    withAnimation(.easeOut(duration: 0.26)) { proxy.scrollTo(book, anchor: .top) }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search books")
            .navigationTitle("Choose passage")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                        .accessibilityLabel("Close passage picker")
                }
            }
            .readerBackground(colors)
        }
        .presentationBackground(colors.paintsBackground ? AnyShapeStyle(colors.background) : AnyShapeStyle(.background))
        .sheetAppearance()
    }

    @ViewBuilder private func row(_ book: BookID) -> some View {
        let isOpen = expanded == book
        let isCurrent = book == request.book
        Button {
            withAnimation(.easeOut(duration: 0.26)) { expanded = isOpen ? nil : book }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(book.metadata.chineseName)
                        .font(typeface.font(size: bookNameSize))
                        .fontWeight(isCurrent ? .semibold : .medium)
                        .foregroundStyle(isCurrent ? colors.accent : colors.text)
                    Text(book.pinyin)
                        .font(.footnote)
                        .foregroundStyle(colors.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 12)
                Text(book.metadata.englishName)
                    .font(.subheadline)
                    .foregroundStyle(colors.muted)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(isOpen ? colors.accent : colors.verseNumber)
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityHint(isOpen ? "Hides chapters" : "Shows chapters")
        .listRowBackground(colors.background)
        .listRowSeparatorTint(colors.divider)
        .id(book)
        if isOpen {
            ChapterChooser(book: book, library: library, selected: isCurrent ? request.chapter : nil) { chapter in
                contexts.open(chapter, verse: 1)
                dismiss()
            }
            .listRowBackground(colors.background)
            .listRowSeparator(.hidden, edges: .top)
            .listRowSeparatorTint(colors.divider)
        }
    }
}

private struct ChapterChooser: View {
    let book: BookID
    let library: Library
    let selected: Int?
    let choose: (ChapterReference) -> Void
    @Environment(\.readerColors) private var colors
    @ScaledMetric(relativeTo: .body) private var width = 56.0
    @ScaledMetric(relativeTo: .body) private var height = 48.0

    static func id(_ book: BookID, _ chapter: Int) -> String { "\(book.rawValue)-\(chapter)" }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: 8)], spacing: 8) {
            ForEach(library.chinese.book(book).chapters, id: \.reference) { chapter in
                let number = chapter.reference.number
                let isSelected = number == selected
                Button { choose(chapter.reference) } label: {
                    Text("\(number)")
                        .font(.callout.weight(isSelected ? .semibold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? colors.accent : colors.text)
                        .frame(maxWidth: .infinity, minHeight: height)
                        .background(isSelected ? colors.accentWash : colors.highlight,
                                    in: RoundedRectangle(cornerRadius: 8))
                        .overlay {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 8).strokeBorder(colors.accent.opacity(0.5), lineWidth: 1)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(book.metadata.chineseName), chapter \(number)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .id(Self.id(book, number))
            }
        }
        .padding(.bottom, 12)
    }
}
