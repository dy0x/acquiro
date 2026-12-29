import BibleKit
import SearchKit
import SettingsKit
import SwiftUI

struct SearchTab: View {
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors

    var body: some View {
        let search = model.search
        NavigationStack {
            Group {
                if case .failed = model.phase {
                    ContentUnavailableView {
                        Label("Search is unavailable", systemImage: "book.closed")
                    } description: {
                        Text("The Bible text bundled with the app could not be read.")
                    } actions: {
                        Button("Try Again") { Task { await model.loadIfNeeded() } }
                            .accessibilityIdentifier("search.tryAgain")
                    }
                } else {
                    phaseContent(search.phase)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .readerBackground(colors)
            .navigationTitle("Search")
            .readerSettingsButton()
            .searchable(
                text: Binding(get: { search.text }, set: { search.edit($0) }),
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "搜索经文或英文…"
            )
            .onSubmit(of: .search) { search.submit() }
        }
    }

    @ViewBuilder private func phaseContent(_ phase: SearchSession.Phase) -> some View {
        switch phase {
        case .recent:
            RecentSearches()
        case .preparing:
            ProgressView("Preparing search")
                .foregroundStyle(colors.muted)
        case .noResults(let query):
            ContentUnavailableView.search(text: query)
        case .results(let results):
            SearchResultsList(results: results)
        }
    }
}

private struct SearchResultsList: View {
    let results: SearchResults
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors

    var body: some View {
        let count = results.results.count
        List {
            if let target = results.goTo {
                Button { model.show(target) } label: { GoToRow(target: target) }
                    .listRowInsets(EdgeInsets(top: 16, leading: 20, bottom: 16, trailing: 20))
                    .listRowBackground(colors.accentWash)
                    .listRowSeparator(.hidden)
                    .accessibilityLabel("Go to \(target.title)")
                    .accessibilityHint("Opens the passage in the Bible tab")
            }
            ForEach(results.results) { result in
                Button { model.show(result, query: results.query) } label: { SearchResultRow(result: result) }
                    .listRowInsets(EdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 20))
                    .listRowBackground(Color.clear)
                    .listRowSeparatorTint(colors.divider)
                    .accessibilityHint("Opens the verse in the Bible tab")
            }
            if count > 0 || results.goTo == nil {
                VStack(spacing: 2) {
                    if results.isCapped {
                        Text("First \(count) results")
                        Text("Try a longer search to narrow the results.")
                    } else {
                        Text("^[\(count) result](inflect: true)")
                    }
                }
                .font(.caption)
                .foregroundStyle(colors.muted)
                .multilineTextAlignment(.center)
                .accessibilityElement(children: .combine)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .id(results.query)
    }
}

/// The passage a reference query names, above the text matches.
private struct GoToRow: View {
    let target: PassageTarget
    @Environment(\.readerColors) private var colors
    @Environment(\.readerTypeface) private var typeface
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let size = ReaderMetrics(dynamicTypeSize: dynamicTypeSize).scaled(20)
        HStack(spacing: 14) {
            Image(systemName: "arrow.forward.circle.fill")
                .font(.title2)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(colors.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(target.title)
                    .font(typeface.font(size: size).weight(.semibold))
                    .foregroundStyle(colors.text)
                Text(Self.action(target))
                    .font(.subheadline)
                    .foregroundStyle(colors.muted)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.muted)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    private static func action(_ target: PassageTarget) -> String {
        switch target {
        case .chapter: "Go to chapter"
        case .verse: "Go to verse"
        }
    }
}

private struct SearchResultRow: View {
    let result: SearchResult
    @Environment(\.readerColors) private var colors
    @Environment(\.readerTypeface) private var typeface
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let size = ReaderMetrics(dynamicTypeSize: dynamicTypeSize).scaled(16)
        VStack(alignment: .leading, spacing: 8) {
            Text(result.title)
                .font(.caption.weight(.semibold))
                .tracking(0.5)
                .foregroundStyle(colors.muted)
            if let hit = result.reading {
                snippet(result.reference.chapter.book.chineseTextTag, hit: hit, font: typeface.font(size: size), size: size)
            }
            if let hit = result.english {
                snippet(EnglishVersion(hit.version)?.shortName ?? "English", hit: hit, font: .system(size: size), size: size)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func snippet(_ version: String, hit: SearchHit, font: Font, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(version)
                .font(.caption2.weight(.bold))
                .tracking(0.3)
                .foregroundStyle(colors.muted)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(colors.background, in: .capsule)
                .overlay(Capsule().strokeBorder(colors.border, lineWidth: 0.5))
            Text(AttributedString(hit.text, highlighting: hit.ranges, with: colors.highlight, matchFont: font.weight(.semibold)))
                .font(font)
                .lineSpacing(size * 0.45)
                .foregroundStyle(colors.text)
                .multilineTextAlignment(.leading)
        }
    }
}
