import BibleKit
import DictionaryKit
import Foundation
import Observation

/// Selection, shared segmentation and chapter stepping without screen geometry.
/// The app supplies dictionary work and a token resolver that preserves its hit testing.
@Observable @MainActor public final class WordLookupSession {
    public private(set) var selection: WordSelection?
    public var isPresented = false {
        didSet { if !isPresented { generation += 1 } }
    }
    public var suspended = false {
        didSet { if suspended { generation += 1 } }
    }
    public var canSelectPrevious: Bool { currentWordIndex().map { $0 > 0 } ?? false }
    public var canSelectNext: Bool { currentWordIndex().map { $0 < words.count - 1 } ?? false }

    private let segment: @MainActor (String) async -> SegmentedText?
    private let didSelect: @MainActor (_ wasPresented: Bool) -> Void
    private let cacheLimit: Int
    @ObservationIgnored private var cache: [VerseReference: SegmentedText] = [:]
    @ObservationIgnored private var pending: [VerseReference: Task<SegmentedText?, Never>] = [:]
    /// Transcript passages, keyed by text: a live passage's id stays while its words change.
    @ObservationIgnored private var passageCache: [String: SegmentedText] = [:]
    @ObservationIgnored private var passagePending: [String: Task<SegmentedText?, Never>] = [:]
    private var words: [(verse: Verse, range: Range<Int>)] = []
    @ObservationIgnored private var chapter: ChapterReference?
    @ObservationIgnored private var chapterGeneration = 0
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var stepInFlight = false

    public init(cacheLimit: Int = 3000,
                segment: @escaping @MainActor (String) async -> SegmentedText?,
                didSelect: @escaping @MainActor (Bool) -> Void = { _ in }) {
        self.cacheLimit = max(0, cacheLimit)
        self.segment = segment
        self.didSelect = didSelect
    }

    public func segmented(_ verse: Verse) async -> SegmentedText? {
        if let cached = cache[verse.reference] { return cached }
        if let running = pending[verse.reference] { return await running.value }
        let task = Task { await segment(verse.text) }
        pending[verse.reference] = task
        let result = await task.value
        pending[verse.reference] = nil
        if cache.count > cacheLimit { cache.removeAll(keepingCapacity: true) }
        cache[verse.reference] = result
        return result
    }

    /// A transcript passage cut into words, shared by every view showing the same text.
    public func segmented(text: String) async -> SegmentedText? {
        if let cached = passageCache[text] { return cached }
        if let running = passagePending[text] { return await running.value }
        let task = Task { await segment(text) }
        passagePending[text] = task
        let result = await task.value
        passagePending[text] = nil
        if passageCache.count > cacheLimit { passageCache.removeAll(keepingCapacity: true) }
        passageCache[text] = result
        return result
    }

    /// Starts synchronously so a dismissal before the task gets CPU time still invalidates it.
    /// Geometry remains in the app's resolver, invoked only while this lookup is current.
    @discardableResult public func lookUp(in verse: Verse, chapter: Chapter?,
        tokenAt: @escaping @MainActor (SegmentedText) -> Int?) -> Task<Void, Never> {
        generation += 1
        let request = generation
        return Task {
            guard !suspended, let segmented = await segmented(verse),
                  request == generation, !suspended, !Task.isCancelled,
                  let index = tokenAt(segmented) else { return }
            select(token: index, in: verse, chapter: chapter, segmented: segmented)
        }
    }

    /// `lookUp(in:chapter:tokenAt:)` for text outside the Bible (a transcript passage): the
    /// same stale-result rules, with the caller making the selection from the chosen token.
    @discardableResult public func lookUp(text: String,
        tokenAt: @escaping @MainActor (SegmentedText) -> Int?,
        selection: @escaping @MainActor (SegmentedText, Int) -> WordSelection?) -> Task<Void, Never> {
        generation += 1
        let request = generation
        return Task {
            guard !suspended, let segmented = await segmented(text: text),
                  request == generation, !suspended, !Task.isCancelled,
                  let index = tokenAt(segmented), segmented.tokens.indices.contains(index),
                  let word = selection(segmented, index) else { return }
            select(word)
        }
    }

    public func select(token index: Int, in verse: Verse, chapter: Chapter?, segmented: SegmentedText) {
        guard !suspended, segmented.tokens.indices.contains(index) else { return }
        let token = segmented.tokens[index]
        select(WordSelection(verse: verse.reference, verseText: verse.text, range: token.wordRange,
                             text: segmented.substring(token.wordRange), entry: token.entry), chapter: chapter)
    }

    /// Also accepts the single-character selection shown when the dictionary cannot open.
    public func select(_ word: WordSelection, chapter: Chapter? = nil) {
        guard !suspended else { return }
        generation += 1
        let wasPresented = isPresented
        selection = word
        isPresented = true
        if let chapter, self.chapter != chapter.reference {
            self.chapter = chapter.reference
            chapterGeneration += 1
            let request = chapterGeneration
            words = []
            Task { await collectWords(in: chapter, request: request) }
        }
        didSelect(wasPresented)
    }

    /// Dismissal leaves the selection available for the sheet's closing animation.
    @discardableResult public func dismiss() -> Bool {
        generation += 1
        let wasPresented = isPresented
        isPresented = false
        return wasPresented
    }

    /// Used when a sheet finishes closing or the reader changes chapter.
    public func clear() {
        dismiss()
        selection = nil
        chapter = nil
        chapterGeneration += 1
        words = []
    }

    private func collectWords(in chapter: Chapter, request: Int) async {
        var collected: [(verse: Verse, range: Range<Int>)] = []
        for verse in chapter.verses {
            guard request == chapterGeneration else { return }
            guard let segmented = await segmented(verse) else { continue }
            for token in segmented.tokens where token.entry != nil {
                collected.append((verse, token.wordRange))
            }
        }
        guard request == chapterGeneration else { return }
        words = collected
    }

    private func currentWordIndex() -> Int? {
        guard let selection else { return nil }
        return words.firstIndex { $0.verse.reference == selection.verse && $0.range == selection.range }
    }

    /// Starts a step immediately; repeated steps while it waits are ignored.
    /// Returns the new selection, or nil when unavailable or superseded.
    public func step(by delta: Int) -> Task<WordSelection?, Never> {
        guard !suspended, isPresented, !stepInFlight, let index = currentWordIndex(),
              (delta == -1 || delta == 1), words.indices.contains(index + delta) else { return Task { nil } }
        let word = words[index + delta]
        let request = generation
        stepInFlight = true
        return Task {
            defer { stepInFlight = false }
            // A destination may have been evicted; compare ranges rather than cached token indices.
            guard let segmented = await segmented(word.verse), request == generation,
                  isPresented, !suspended, !Task.isCancelled,
                  let token = segmented.tokens.firstIndex(where: { $0.wordRange == word.range && $0.entry != nil }) else { return nil }
            select(token: token, in: word.verse, chapter: nil, segmented: segmented)
            return selection
        }
    }
}
