import BibleKit
import Foundation
import Observation
import SettingsKit

/// The two bundled Bibles and the reader's page order, parsed once at launch.
struct Library: Sendable {
    let chinese: Bible
    let english: Bible
    let sequence: ReadingSequence

    enum LoadError: Error { case missingResource(String) }

    /// Parses both texts in parallel, off the main actor (about 0.3 s each on a Mac).
    static func loadBundled() async throws -> Library {
        async let chinese = parse("CUVS", version: .cuv, parser: CUVParser())
        async let english = parse("bsb", version: .bsb, parser: BSBParser())
        let cuv = try await chinese
        return Library(chinese: cuv, english: try await english, sequence: ReadingSequence(cuv))
    }

    private static func parse(_ name: String, version: BibleVersion, parser: some BibleParser) throws -> Bible {
        guard let url = Bundle.main.url(forResource: name, withExtension: "txt") else {
            throw LoadError.missingResource(name)
        }
        return try Bible(contentsOf: url, version: version, parser: parser)
    }
}

enum BibleRoute: Hashable {
    case book(BookID)
    case verses(ChapterReference)
    case reader
}

/// App state for the Bible tab. Views read it and call its intents; persistence goes
/// through the SettingsKit store, never UserDefaults directly.
@Observable @MainActor final class AppModel {
    enum Phase {
        case loading
        case failed
        case ready(Library)
    }

    private(set) var phase = Phase.loading
    private(set) var settings: ReaderSettings
    var path: [BibleRoute] = []
    /// The reader's visible page, bound to the pager's scroll position.
    var page: ReaderPage? {
        didSet {
            guard page != oldValue else { return }
            chromeVisible = true
            lookup.clear()
            if case .chapter(let reference) = page { remember(reference) }
        }
    }
    /// A verse the reader should scroll to once its chapter is on screen.
    var focusVerse: VerseReference?
    /// Whether the floating previous/next buttons show; they hide while reading downwards.
    var chromeVisible = true
    /// Tap-to-lookup: the dictionary, segmented verses and the selected word.
    let lookup = LookupModel()

    private let store: SettingsStore

    init(store: SettingsStore = UserDefaultsSettingsStore()) {
        self.store = store
        settings = store.load()
    }

    func loadIfNeeded() async {
        if case .ready = phase { return }
        // Opens alongside the Bibles; the reader shows without it if it fails.
        lookup.openDictionary()
        phase = .loading
        do {
            let library = try await Library.loadBundled()
            phase = .ready(library)
            // Reopen where the reader left off, with the book list one step back. A clean
            // install starts on the book list; choosing a chapter sets the page.
            if let chapter = library.chinese.resumeChapter(for: settings.readingPosition) {
                page = .chapter(chapter)
                path = [.reader]
            }
        } catch {
            phase = .failed
        }
    }

    /// Opens a chapter in the reader that is already showing.
    func open(_ chapter: ChapterReference, verse: Int? = nil) {
        page = .chapter(chapter)
        if let verse, case .ready(let library) = phase {
            focusVerse = library.chinese.verseReference(book: chapter.book, chapter: chapter.number, number: verse)
        }
    }

    /// Opens a chapter from the book list and pushes the reader.
    func read(_ chapter: ChapterReference, verse: Int) {
        open(chapter, verse: verse)
        path.append(.reader)
    }

    /// Follows the reader's vertical scrolling, as the Flutter shell does: hide on a
    /// downward move, show again on an upward move or at the top.
    func readerScrolled(by delta: CGFloat, offset: CGFloat) {
        let visible = offset <= 0 || delta < -4 ? true : delta > 4 ? false : chromeVisible
        if visible != chromeVisible { chromeVisible = visible }
    }

    /// Changes reader settings and saves them; the reader and every open sheet update at once.
    func updateSettings(_ change: (inout ReaderSettings) -> Void) {
        var edited = settings
        change(&edited)
        guard edited != settings else { return }
        settings = edited
        store.save(edited)
    }

    private func remember(_ reference: ChapterReference) {
        let position = ReadingPosition(reference)
        guard settings.readingPosition != position else { return }
        settings.readingPosition = position
        store.save(settings)
    }
}
