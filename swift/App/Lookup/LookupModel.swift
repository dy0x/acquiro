import BibleKit
import DictionaryKit
import Foundation
import Observation
import UIKit

/// The selected word: where it is, what was tapped and what the dictionary says.
struct WordSelection: Equatable {
    let verse: VerseReference
    /// The verse text, shown as context in the sheet.
    let verseText: String
    /// The word's UTF-16 range in the verse, which the reader highlights.
    let range: Range<Int>
    let text: String
    /// Nil when the word is unknown or the dictionary could not be opened.
    let entry: DictionaryEntry?
}

struct RevealRequest: Equatable {
    let verse: VerseReference
    let id: Int
}

/// Word lookup for the reader: opens the offline dictionary, segments verses off the main
/// actor and caches them, and holds the single selected word and the definition sheet.
@Observable @MainActor final class LookupModel {
    enum Status: Equatable {
        case opening
        case ready
        /// The bundled index is missing or invalid; the reader still works without lookup.
        case unavailable(String)
    }

    private(set) var status = Status.opening
    private(set) var selection: WordSelection?
    /// Bound to the definition sheet.
    var isPresented = false
    /// True while another sheet that leaves the reader live is up; taps do not look up then.
    var suspended = false {
        didSet { if suspended { tapGeneration += 1 } }
    }
    /// Asks the chapter page to scroll a verse clear of the sheet. The counter makes a
    /// repeated request for the same verse still count as a change.
    private(set) var reveal: RevealRequest?
    private(set) var canSelectPrevious = false
    private(set) var canSelectNext = false
    /// The section the sheet shows and the ones it offers. Opening the sheet goes back to
    /// Meaning; another word while it is open keeps the reader's choice, as in Flutter.
    private(set) var sections = SectionState(available: DefinitionSection.available)

    @ObservationIgnored private var dictionary: ChineseDictionary?
    @ObservationIgnored private var cache: [VerseReference: SegmentedText] = [:]
    @ObservationIgnored private var pending: [VerseReference: Task<SegmentedText?, Never>] = [:]
    @ObservationIgnored private var chapter: Chapter?
    /// Bumped whenever a pending asynchronous tap must be dropped: a newer tap, dismissal,
    /// a chapter change or another sheet opening.
    @ObservationIgnored private var tapGeneration = 0
    /// A step waiting on segmentation; further steps are ignored until it lands.
    @ObservationIgnored private var stepInFlight = false
    /// Every known word in the selected word's chapter, in reading order, for previous/next.
    @ObservationIgnored private var words: [(verse: Verse, token: Int, range: Range<Int>)] = []
    @ObservationIgnored private var afterDismiss: (() -> Void)?
    @ObservationIgnored private var revealCount = 0

    var isReady: Bool { status == .ready }

    /// Opens the bundled index on a background thread. Failing leaves the reader usable.
    func openDictionary() {
        guard dictionary == nil, status == .opening else { return }
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<ChineseDictionary, OpenError> in
                guard let url = Bundle.main.url(forResource: "dictionary", withExtension: "sqlite") else {
                    return .failure(.missing)
                }
                do { return .success(try ChineseDictionary(indexURL: url)) } catch { return .failure(.invalid) }
            }.value
            switch result {
            case .success(let opened):
                dictionary = opened
                status = .ready
            case .failure(.missing):
                status = .unavailable("The offline dictionary is missing from this build.")
            case .failure(.invalid):
                status = .unavailable("The offline dictionary could not be opened.")
            }
        }
    }

    private enum OpenError: Error { case missing, invalid }

    /// The verse cut into words, from the cache or segmented on the dictionary's actor.
    func segmented(_ verse: Verse) async -> SegmentedText? {
        if let cached = cache[verse.reference] { return cached }
        guard let dictionary else { return nil }
        if let running = pending[verse.reference] { return await running.value }
        let text = verse.text
        let task = Task { try? await dictionary.segmented(text) }
        pending[verse.reference] = task
        let result = await task.value
        pending[verse.reference] = nil
        // Segmented verses hold their dictionary entries; a few thousand is plenty for paging.
        if cache.count > 3000 { cache.removeAll(keepingCapacity: true) }
        cache[verse.reference] = result
        return result
    }

    // MARK: Taps

    /// Handles a tap at `point` in a verse's text view. Returns false when the tap was not on
    /// a word and nothing was dismissed, so the row can do its own tap (reveal the English).
    func tap(_ point: CGPoint, in view: ChineseTextView?, verse: Verse, chapter: Chapter?, segmented: SegmentedText?) -> Bool {
        guard !suspended else { return false }
        tapGeneration += 1
        guard let view else { return dismissIfPresented() }
        if let segmented {
            let words = segmented.tokens.map(\.wordRange)
            guard let index = view.wordIndex(at: point, in: words) else { return dismissIfPresented() }
            select(token: index, in: verse, chapter: chapter, segmented: segmented)
            requestReveal(verse.reference, for: view, at: point)
            return true
        }
        // Not segmented: the dictionary is opening, failed, or this verse is still in flight.
        guard let offset = view.characterIndex(at: point),
              let character = Self.character(in: verse.text, at: offset),
              character.isHan else { return dismissIfPresented() }
        if isReady {
            let generation = tapGeneration
            Task {
                guard let segmented = await self.segmented(verse) else { return }
                guard generation == self.tapGeneration, !self.suspended else { return }
                if let index = view.wordIndex(at: point, in: segmented.tokens.map(\.wordRange)) {
                    self.select(token: index, in: verse, chapter: chapter, segmented: segmented)
                }
            }
        } else {
            show(WordSelection(verse: verse.reference, verseText: verse.text, range: character.range, text: character.text, entry: nil))
        }
        requestReveal(verse.reference, for: view, at: point)
        return true
    }

    /// Closes the sheet if it is open. Returns whether it was.
    @discardableResult func dismissIfPresented() -> Bool {
        tapGeneration += 1
        guard isPresented else { return false }
        isPresented = false
        return true
    }

    /// Closes the sheet, then runs `action` once it has gone, so another sheet can present.
    func dismiss(then action: @escaping () -> Void) {
        tapGeneration += 1
        guard isPresented else { action(); return }
        afterDismiss = action
        isPresented = false
    }

    /// Called by the sheet when it has finished dismissing.
    func sheetDismissed() {
        tapGeneration += 1
        selection = nil
        canSelectPrevious = false
        canSelectNext = false
        let action = afterDismiss
        afterDismiss = nil
        action?()
    }

    /// Clears the selection without animation, for a chapter change.
    func clear() {
        tapGeneration += 1
        guard selection != nil || isPresented else { return }
        isPresented = false
        selection = nil
    }

    func selectPrevious() { step(by: -1) }
    func selectNext() { step(by: 1) }

    // MARK: Selection

    /// Selects a word directly, for the verse's accessibility actions.
    func lookUp(token index: Int, in verse: Verse, chapter: Chapter?, segmented: SegmentedText) {
        select(token: index, in: verse, chapter: chapter, segmented: segmented)
    }

    private func select(token index: Int, in verse: Verse, chapter: Chapter?, segmented: SegmentedText) {
        let token = segmented.tokens[index]
        show(WordSelection(verse: verse.reference, verseText: verse.text, range: token.wordRange,
                           text: segmented.substring(token.wordRange), entry: token.entry))
        if let chapter, self.chapter?.reference != chapter.reference {
            self.chapter = chapter
            words = []
            Task { await collectWords(in: chapter) }
        } else {
            updateSteps()
        }
    }

    private func show(_ selection: WordSelection) {
        // Sections will depend on the word (Characters for Chinese) and on AI settings.
        let offered = DefinitionSection.available
        if isPresented { sections.moved(offering: offered) } else { sections.opened(offering: offered) }
        self.selection = selection
        isPresented = true
        updateSteps()
    }

    /// Segments the whole chapter so previous/next can cross verses, as the Flutter panel does.
    private func collectWords(in chapter: Chapter) async {
        var collected: [(verse: Verse, token: Int, range: Range<Int>)] = []
        for verse in chapter.verses {
            guard let segmented = await segmented(verse) else { continue }
            for (index, token) in segmented.tokens.enumerated() where token.entry != nil {
                collected.append((verse, index, token.wordRange))
            }
        }
        guard self.chapter?.reference == chapter.reference else { return }
        words = collected
        updateSteps()
    }

    private func currentWordIndex() -> Int? {
        guard let selection else { return nil }
        // Compares stored ranges, not the cache, which may have been evicted since.
        return words.firstIndex { $0.verse.reference == selection.verse && $0.range == selection.range }
    }

    private func updateSteps() {
        let index = currentWordIndex()
        canSelectPrevious = index.map { $0 > 0 } ?? false
        canSelectNext = index.map { $0 < words.count - 1 } ?? false
    }

    private func step(by delta: Int) {
        guard let index = currentWordIndex(), words.indices.contains(index + delta) else { return }
        guard !stepInFlight else { return }
        let word = words[index + delta]
        let from = selection
        let generation = tapGeneration
        stepInFlight = true
        Task {
            defer { self.stepInFlight = false }
            // The destination verse may have left the cache; segment it again if so.
            guard let segmented = await self.segmented(word.verse), word.token < segmented.tokens.count,
                  generation == self.tapGeneration, self.isPresented, !self.suspended, self.selection == from else { return }
            let token = segmented.tokens[word.token]
            let changesVerse = word.verse.reference != from?.verse
            self.show(WordSelection(verse: word.verse.reference, verseText: word.verse.text, range: token.wordRange,
                                    text: segmented.substring(token.wordRange), entry: token.entry))
            if changesVerse { self.revealCount += 1; self.reveal = RevealRequest(verse: word.verse.reference, id: self.revealCount) }
        }
    }

    /// The character at a UTF-16 offset, with its range.
    private static func character(in text: String, at offset: Int) -> (text: String, range: Range<Int>, isHan: Bool)? {
        var cursor = 0
        for scalar in text.unicodeScalars {
            let end = cursor + scalar.utf16.count
            if offset < end { return (String(scalar), cursor..<end, scalar.properties.isIdeographic) }
            cursor = end
        }
        return nil
    }

    /// Scrolls the tapped verse up when the tap is low enough that the sheet would cover it.
    private func requestReveal(_ verse: VerseReference, for view: UIView, at point: CGPoint) {
        guard let window = view.window else { return }
        let y = view.convert(point, to: window).y
        guard y > window.bounds.height * 0.5 else { return }
        revealCount += 1
        reveal = RevealRequest(verse: verse, id: revealCount)
    }
}
