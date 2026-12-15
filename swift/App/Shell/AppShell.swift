import ReaderKit
import SettingsKit
import SwiftUI

enum AppTab: Hashable {
    case bible
    case search
    case listen
    case more
}

struct AppShell: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The window's frame, nil until it is first measured.
    @State private var frame: CGRect?

    var body: some View {
        @Bindable var model = model
        let recording = model.listen.recordingBar(onListenTab: model.tab == .listen)
        let placement = model.recordingPlacement
        TabView(selection: $model.tab) {
            Tab("Bible", systemImage: "book", value: AppTab.bible) {
                BibleTab()
            }
            // An ordinary tab, not the search role: that role pins the tab after More.
            Tab("Search", systemImage: "magnifyingglass", value: AppTab.search) {
                SearchTab()
            }
            Tab("Listen", systemImage: "waveform", value: AppTab.listen) {
                ListenTab()
            }
            Tab("More", systemImage: "ellipsis", value: AppTab.more) {
                MoreTab()
            }
        }
        // The floating tab bar at the top at regular width, the bottom tab bar at compact width
        // (iPhone and a narrow Split View window). No sidebar: the owner found it wasted reading
        // width. The system decides by size class, not by device.
        .tabViewStyle(.tabBarOnly)
        // A live transcript keeps scrolling down, which would keep the tab bar shrunk on Listen.
        .tabBarMinimizeBehavior(model.tab == .listen && recording != nil ? .never : .onScrollDown)
        .tabViewBottomAccessory(isEnabled: recording != nil && placement == .bottomAccessory) {
            if let recording { RecordingAccessory(bar: recording) }
        }
        .overlay(alignment: .bottom) {
            if case .island(let offersColumn)? = placement, let recording {
                RecordingIsland(bar: recording, offersColumn: offersColumn)
                    .frame(maxWidth: .infinity)
                    .padding(clearOfPanel)
                    // Level with the reader's chapter buttons.
                    .padding(.bottom, 8)
                    .transition(.opacity)
            }
        }
        .animation(.snappy(duration: 0.3), value: placement)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        .onChange(of: window, initial: true) { model.window = window }
        .modifier(ReaderTheming(settings: model.settings))
        .windowAppearance(model.settings.theme)
        .onChange(of: scenePhase) {
            if scenePhase == .active { model.sceneBecameActive() } else { model.sceneLeftForeground() }
        }
    }
}

private extension AppShell {
    var window: ShellWindow {
        let base = ChineseLine.basePointSize(model.settings.textSize)
        return ShellWindow(width: WidthClass(sizeClass), points: frame.map { Double($0.width) },
                           fontScale: ReaderMetrics(dynamicTypeSize: dynamicTypeSize).scaled(base) / base)
    }

    /// Centres the island in the part of the window the definition panel leaves, on whichever
    /// side the panel is.
    var clearOfPanel: EdgeInsets {
        guard let frame, let panel = model.lookup.panelFrame, panel.intersects(frame) else { return EdgeInsets() }
        return panel.midX < frame.midX
            ? EdgeInsets(top: 0, leading: panel.maxX - frame.minX, bottom: 0, trailing: 0)
            : EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: frame.maxX - panel.minX)
    }
}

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
                case .ready(let reader):
                    let library = reader.library
                    BookListView()
                        .navigationDestination(for: BibleRoute.self) { route in
                            switch route {
                            case .book(let book): ChapterGridView(book: book, library: library)
                            case .verses(let chapter): VerseGridView(chapter: chapter, library: library)
                            case .reader: ReaderView(library: library).environment(reader.contexts)
                            }
                        }
                }
            }
            .readerBackground(colors)
            .navigationTitle("圣经")
        }
    }
}
