import SettingsKit
import SwiftUI

/// The top-level sections. Search, Listen and More join as later milestones land:
/// add a case here and a `Tab` in `AppShell`.
enum AppTab: Hashable {
    case bible
}

struct AppShell: View {
    @Environment(AppModel.self) private var model
    @State private var tab = AppTab.bible

    var body: some View {
        TabView(selection: $tab) {
            Tab("Bible", systemImage: "book", value: AppTab.bible) {
                BibleTab()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .modifier(ReaderTheming(settings: model.settings))
        .preferredColorScheme(model.settings.theme.colorScheme)
    }
}

/// The Bible tab: the book list at the root, then chapters, verses and the reader.
struct BibleTab: View {
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.path) {
            Group {
                switch model.phase {
                case .loading:
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityLabel("Loading the Bible")
                case .failed:
                    ContentUnavailableView {
                        Label("Could not load the Bible", systemImage: "book.closed")
                    } description: {
                        Text("The Bible text bundled with the app could not be read.")
                    } actions: {
                        Button("Try Again") { Task { await model.loadIfNeeded() } }
                    }
                case .ready(let library):
                    BookListView()
                        .navigationDestination(for: BibleRoute.self) { route in
                            switch route {
                            case .book(let book): ChapterGridView(book: book, library: library)
                            case .verses(let chapter): VerseGridView(chapter: chapter, library: library)
                            case .reader: ReaderView(library: library)
                            }
                        }
                }
            }
            .readerBackground(colors)
            .navigationTitle("圣经")
        }
    }
}
