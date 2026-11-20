import SettingsKit
import SwiftUI

/// The top-level sections. `AppShell`'s `TabView` sets the order: Bible, Search, More, as
/// in Flutter. Listen joins in a later milestone, before More: add a case here and a `Tab`
/// in `AppShell`. `AppModel.tab` holds the selection.
enum AppTab: Hashable {
    case bible
    case search
    case more
}

struct AppShell: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            Tab("Bible", systemImage: "book", value: AppTab.bible) {
                BibleTab()
            }
            // An ordinary tab, not the search role: that role pins the tab after More.
            Tab("Search", systemImage: "magnifyingglass", value: AppTab.search) {
                SearchTab()
            }
            Tab("More", systemImage: "ellipsis", value: AppTab.more) {
                MoreTab()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .modifier(ReaderTheming(settings: model.settings))
        .windowAppearance(model.settings.theme)
        .onChange(of: scenePhase) { if scenePhase == .active { model.sceneBecameActive() } }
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
