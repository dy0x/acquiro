import BibleKit
import SwiftUI

/// A book's chapters as tiles, as in the Flutter chapter grid.
struct ChapterGridView: View {
    let book: BookID
    let library: Library

    var body: some View {
        NumberGrid(prompt: "Select a chapter", count: library.chinese.book(book).chapterCount) { number in
            NavigationLink(value: BibleRoute.verses(library.chinese.chapterReference(book: book, number: number)!)) {
                NumberTile(number: number)
            }
            .accessibilityLabel("Chapter \(number)")
        }
        .navigationTitle(book.metadata.chineseName)
        .navigationSubtitle(book.metadata.englishName)
        .toolbarTitleDisplayMode(.inline)
    }
}

/// A chapter's verses as tiles; choosing one opens the reader at that verse.
struct VerseGridView: View {
    let chapter: ChapterReference
    let library: Library
    @Environment(AppModel.self) private var model

    var body: some View {
        NumberGrid(prompt: "Select a verse", count: library.chinese.chapter(chapter)?.verses.count ?? 0) { number in
            Button { model.read(chapter, verse: number) } label: { NumberTile(number: number) }
                .accessibilityLabel("Verse \(number)")
        }
        .navigationTitle("\(chapter.book.metadata.chineseName) \(chapter.number)")
        .toolbarTitleDisplayMode(.inline)
    }
}

private struct NumberGrid<Cell: View>: View {
    let prompt: String
    let count: Int
    @ViewBuilder let cell: (Int) -> Cell
    @Environment(\.readerColors) private var colors
    @ScaledMetric(relativeTo: .body) private var minimum = 54.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(prompt)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(colors.muted)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum, maximum: minimum * 1.5), spacing: 10)], spacing: 10) {
                    ForEach(0..<count, id: \.self) { index in
                        cell(index + 1).buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 32)
        }
        .readerBackground(colors)
    }
}

private struct NumberTile: View {
    let number: Int
    @Environment(\.readerColors) private var colors
    /// Matches the grid's column minimum, so tiles are at least square and fit "176".
    @ScaledMetric(relativeTo: .body) private var height = 54.0

    var body: some View {
        Text("\(number)")
            .font(.callout)
            .monospacedDigit()
            .foregroundStyle(colors.text)
            .lineLimit(1)
            // An explicit height: `aspectRatio` here took the grid's open height proposal
            // as the text's line height and squeezed two-digit numbers to "…".
            .frame(maxWidth: .infinity, minHeight: height)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(colors.border, lineWidth: 0.5))
            .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}
