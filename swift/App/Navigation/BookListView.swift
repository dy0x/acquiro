import BibleKit
import SwiftUI

/// The 66 books in canon order, grouped by testament: Chinese name first, English beneath.
struct BookListView: View {
    @Environment(\.readerColors) private var colors

    var body: some View {
        List {
            section("Old Testament", .oldTestament)
            section("New Testament", .newTestament)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .readerBackground(colors)
        .readerSettingsButton()
    }

    private func section(_ title: String, _ group: CanonGroup) -> some View {
        Section {
            ForEach(BookID.allCases.filter { $0.metadata.group == group }, id: \.self) { book in
                NavigationLink(value: BibleRoute.book(book)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(book.metadata.chineseName)
                            .font(.body)
                            .foregroundStyle(colors.text)
                        Text(book.metadata.englishName)
                            .font(.caption)
                            .foregroundStyle(colors.muted)
                    }
                    .padding(.vertical, 6)
                }
                .listRowBackground(colors.background)
                .listRowSeparatorTint(colors.divider)
            }
        } header: {
            Text(title)
                .textCase(.uppercase)
                .font(.caption2.weight(.semibold))
                .tracking(1.4)
                .foregroundStyle(colors.muted)
                .padding(.top, 16)
        }
    }
}
