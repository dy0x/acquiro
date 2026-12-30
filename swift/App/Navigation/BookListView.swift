import BibleKit
import SwiftUI

struct BookListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors

    var body: some View {
        let books = BookID.listed(showingDeuterocanon: model.settings.showDeuterocanon)
        List {
            ForEach(CanonGroup.allCases, id: \.self) { group in
                let members = books.filter { $0.metadata.group == group }
                if !members.isEmpty { section(group, members) }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .readerBackground(colors)
        .readerSettingsButton()
    }

    private func section(_ group: CanonGroup, _ members: [BookID]) -> some View {
        Section {
            ForEach(members, id: \.self) { book in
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
            Text(group.title)
                .textCase(.uppercase)
                .font(.caption2.weight(.semibold))
                .tracking(1.4)
                .foregroundStyle(colors.muted)
                .padding(.top, 16)
        }
    }
}

extension CanonGroup {
    var title: String {
        switch self {
        case .oldTestament: "Old Testament"
        case .deuterocanon: "Deuterocanon"
        case .newTestament: "New Testament"
        }
    }
}
