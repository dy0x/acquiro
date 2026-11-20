import BibleKit
import SwiftUI

/// The page before each book's first chapter: its Chinese name set in copybook (田字格)
/// squares, read top to bottom, with the English name and a way into its chapters.
struct TitlePage: View {
    let book: BookID
    let chapterCount: Int
    let showChapters: () -> Void
    @Environment(\.readerColors) private var colors

    var body: some View {
        let characters = book.metadata.chineseName.map(String.init)
        // Up to five characters stand in one column. Longer names (帖撒罗尼迦前书) split
        // into two, read right to left as in vertical print.
        let perColumn = characters.count <= 5 ? characters.count : (characters.count + 1) / 2
        let cell: CGFloat = characters.count <= 5 ? 64 : 56
        let columns = stride(from: 0, to: characters.count, by: perColumn).map {
            Array(characters[$0..<min($0 + perColumn, characters.count)])
        }
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(Array(columns.enumerated().reversed()), id: \.offset) { _, column in
                    VStack(spacing: 0) {
                        ForEach(Array(column.enumerated()), id: \.offset) { _, character in
                            CopybookCell(character: character, size: cell)
                        }
                    }
                }
            }
            .accessibilityElement()
            .accessibilityLabel("\(book.metadata.chineseName), \(book.metadata.englishName)")
            Text(book.metadata.englishName)
                .font(.subheadline)
                .tracking(0.6)
                .foregroundStyle(colors.muted)
                .padding(.top, 14)
                .accessibilityHidden(true)
            Button(action: showChapters) {
                HStack(spacing: 2) {
                    Text(chapterCount == 1 ? "1 chapter" : "\(chapterCount) chapters")
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                }
                .font(.subheadline)
                .frame(minHeight: 44)
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// One character in a square frame with faint dashed centre lines, in the accent colour.
/// The character keeps a fixed size: it is a title, laid out as a grid.
private struct CopybookCell: View {
    let character: String
    let size: CGFloat
    @Environment(\.readerColors) private var colors

    var body: some View {
        ZStack {
            Canvas { context, canvas in
                let frame = Path(CGRect(origin: .zero, size: canvas))
                context.stroke(frame, with: .color(colors.accent.opacity(0.36)), lineWidth: 1.1)
                var guides = Path()
                guides.move(to: CGPoint(x: canvas.width / 2, y: 0))
                guides.addLine(to: CGPoint(x: canvas.width / 2, y: canvas.height))
                guides.move(to: CGPoint(x: 0, y: canvas.height / 2))
                guides.addLine(to: CGPoint(x: canvas.width, y: canvas.height / 2))
                // Guides sit well below the strokes so the character reads first.
                context.stroke(guides, with: .color(colors.accent.opacity(0.18)),
                               style: StrokeStyle(lineWidth: 0.7, dash: [2, 3]))
            }
            Text(character)
                // Noto Serif SC whatever the reader font, as in the Flutter copybook cell.
                .font(ReaderTypeface(font: .serif, bold: true).font(size: size * 0.7))
                .foregroundStyle(colors.text)
        }
        .frame(width: size, height: size)
        .dynamicTypeSize(.large)
    }
}
