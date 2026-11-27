import BibleKit
import DictionaryKit
import Foundation
import Observation

@Observable @MainActor public final class WordLookupSession {
    public private(set) var selection: WordSelection?
    public var isPresented = false {
        didSet { if !isPresented { generation += 1 } }
    }
    public var suspended = false {
        didSet { if suspended { generation += 1 } }
    }
    public private(set) var reveal: LookupReveal?
    public var canSelectPrevious: Bool { currentWordIndex().map { $0 > 0 } ?? false }
    public var canSelectNext: Bool { currentWordIndex().map { $0 < words.count - 1 } ?? false }

    private let segment: @MainActor (String) async -> SegmentedText?
    private let didSelect: @MainActor (_ wasPresented: Bool) -> Void
    private let cacheLimit: Int
    /// Segmentation by text: a transcript passage keeps its id while its text is revised.
    @ObservationIgnored private var cache: [String: SegmentedText] = [:]
    @ObservationIgnored private var pending: [String: Task<SegmentedText?, Never>] = [:]
    private var words: [(verse: Verse, range: Range<Int>)] = []
    @ObservationIgnored private var chapter: ChapterReference?
    @ObservationIgnored private var chapterGeneration = 0
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var stepInFlight = false
    @ObservationIgnored private var revealCount = 0

    public init(cacheLimit: Int = 3000,
                segment: @escaping @MainActor (String) async -> SegmentedText?,
                didSelect: @escaping @MainActor (Bool) -> Void = { _ in }) {
        self.cacheLimit = max(0, cacheLimit)
        self.segment = segment
        self.didSelect = didSelect
    }

    public func segmented(_ text: LookupText) async -> SegmentedText? {
        await segmented(text.context)
    }

    private func segmented(_ text: String) async -> SegmentedText? {
        if let cached = cache[text] { return cached }
        if let running = pending[text] { return await running.value }
        let task = Task { await segment(text) }
        pending[text] = task
        let result = await task.value
        pending[text] = nil
        if cache.count > cacheLimit { cache.removeAll(keepingCapacity: true) }
        cache[text] = result
        return result
    }

    /// Selects the word under the point. `segmented` is what the view has for the text so far.
    /// Before segmentation a Han character is looked up once it arrives, or chosen alone while
    /// the dictionary is not ready. A point that is not on a word dismisses; `nil` means the
    /// text has no view yet.
    @discardableResult public func tap(_ text: LookupText, at point: LookupPoint?, segmented: SegmentedText?,
                                       dictionaryReady: Bool) -> LookupTap {
        guard !suspended else { return .missed(dismissed: false) }
        guard let point else { return .missed(dismissed: dismiss()) }
        let result: LookupTap
        if let segmented {
            guard let index = point.wordIndex(text.viewRanges(segmented)),
                  let word = text.word(token: index, in: segmented) else { return .missed(dismissed: dismiss()) }
            select(word, chapter: text.chapter)
            result = .selected
        } else {
            guard let character = point.characterIndex().flatMap(text.hanCharacter(atView:)) else {
                return .missed(dismissed: dismiss())
            }
            if dictionaryReady {
                result = .lookingUp(lookUp(text, at: point))
            } else {
                select(character)
                result = .selected
            }
        }
        if point.revealsWord { requestReveal(of: text.source) }
        return result
    }

    /// The known word under a held finger, for the hold card. Unknown words are not offered.
    public func heldWord(in text: LookupText, at point: LookupPoint, segmented: SegmentedText?) -> WordSelection? {
        guard !suspended, let segmented, let index = point.wordIndex(text.viewRanges(segmented)),
              let word = text.word(token: index, in: segmented), word.entry != nil else { return nil }
        return word
    }

    /// Selects a token directly, as the accessibility actions do.
    public func lookUp(token index: Int, in text: LookupText, segmented: SegmentedText) {
        guard !suspended, let word = text.word(token: index, in: segmented) else { return }
        select(word, chapter: text.chapter)
    }

    /// Starts synchronously so a dismissal before the task gets CPU time still invalidates it.
    /// The point is measured only while this lookup is current.
    private func lookUp(_ text: LookupText, at point: LookupPoint) -> Task<Void, Never> {
        generation += 1
        let request = generation
        return Task {
            guard !suspended, let segmented = await segmented(text),
                  request == generation, !suspended, !Task.isCancelled,
                  let index = point.wordIndex(text.viewRanges(segmented)),
                  let word = text.word(token: index, in: segmented) else { return }
            select(word, chapter: text.chapter)
        }
    }

    private func requestReveal(of source: WordSource) {
        revealCount += 1
        reveal = LookupReveal(source: source, id: revealCount)
    }

    private func select(_ word: WordSelection, chapter: Chapter? = nil) {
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
            guard let segmented = await segmented(verse.text) else { continue }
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
        let previous = selection?.verse
        let request = generation
        stepInFlight = true
        return Task {
            defer { stepInFlight = false }
            let text = LookupText.verse(word.verse, in: nil)
            guard let segmented = await segmented(text), request == generation,
                  isPresented, !suspended, !Task.isCancelled,
                  let token = segmented.tokens.firstIndex(where: { $0.wordRange == word.range && $0.entry != nil }),
                  let selected = text.word(token: token, in: segmented) else { return nil }
            select(selected)
            if word.verse.reference != previous { requestReveal(of: selected.source) }
            return selection
        }
    }
}
