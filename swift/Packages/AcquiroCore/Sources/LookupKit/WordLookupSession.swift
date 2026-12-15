import BibleKit
import DictionaryKit
import Foundation
import ListenKit
import Observation

/// A screen that shows the definition sheet for its own words: the Bible reader for verses,
/// Listen for transcript lines, or the reader for a live transcript shown beside it.
public enum WordLookupHost: Hashable, Sendable {
    case reader
    case transcript
}

public extension WordSource {
    /// The screen whose definition sheet shows a word from this source.
    var host: WordLookupHost {
        switch self {
        case .verse: .reader
        case .transcript: .transcript
        }
    }
}

@Observable @MainActor public final class WordLookupSession {
    public private(set) var selection: WordSelection?
    public private(set) var isPresented = false {
        didSet { if !isPresented { generation += 1 } }
    }
    public var suspended = false {
        didSet { if suspended { generation += 1 } }
    }
    public private(set) var reveal: LookupReveal?
    /// Whether the selection's text has words to step through: a verse's chapter, or the transcript it was shown in.
    public var canStep: Bool {
        switch selection?.source {
        case .verse?: true
        case .transcript(let passage)?: transcripts[passage.session] != nil
        case nil: false
        }
    }
    public var canSelectPrevious: Bool { currentWordIndex().map { $0 > 0 } ?? false }
    public var canSelectNext: Bool { currentWordIndex().map { $0 < stepWords.count - 1 } ?? false }

    private let segment: @MainActor (String) async -> SegmentedText?
    private let didSelect: @MainActor (_ wasPresented: Bool) -> Void
    private let cacheLimit: Int
    /// Segmentation by text: a transcript passage keeps its id while its text is revised.
    @ObservationIgnored private var cache: [String: SegmentedText] = [:]
    @ObservationIgnored private var pending: [String: Task<SegmentedText?, Never>] = [:]
    private var words: [StepWord] = []
    @ObservationIgnored private var chapter: ChapterReference?
    @ObservationIgnored private var chapterGeneration = 0
    /// The transcripts on screen, by session, as their views show them.
    private var transcripts: [UUID: [LookupText]] = [:]
    /// The known words of the transcript the selection is in, kept apart from the chapter's.
    private var transcriptWords: [StepWord] = []
    @ObservationIgnored private var transcript: UUID?
    @ObservationIgnored private var transcriptGeneration = 0
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var stepInFlight = false
    @ObservationIgnored private var revealCount = 0
    /// The blocks the text views draw, by the verses or transcript line they show.
    @ObservationIgnored private var blocks: [[LookupText.Place]: LookupBlock] = [:]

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

    func cachedSegmentation(_ text: String) -> SegmentedText? { cache[text] }

    func segmented(_ text: String) async -> SegmentedText? {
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

    /// The block for a text view showing `texts`: one verse, one transcript line, or a paragraph's
    /// verses. The same verses or line get the same block, which takes a line's newest text. Blocks
    /// are forgotten when the reader shows another chapter and when their transcript line is no
    /// longer shown.
    public func block(for texts: [LookupText]) -> LookupBlock {
        precondition(!texts.isEmpty, "A text view shows at least one lookup text")
        let key = texts.map(\.place)
        if let block = blocks[key] {
            block.texts = texts
            return block
        }
        let block = LookupBlock(texts, session: self)
        blocks[key] = block
        return block
    }

    /// The chapter the reader now shows. Blocks for other chapters' verses are forgotten.
    public func showChapter(_ chapter: ChapterReference?) {
        blocks = blocks.filter { key, _ in
            key.allSatisfy { if case .verse(let verse) = $0 { verse.chapter == chapter } else { true } }
        }
    }

    /// Selects the word under the point. `segmented` is what the view has for the text so far.
    /// Before segmentation a Han character is looked up once it arrives, or chosen alone while
    /// the dictionary is not ready. A point that is not on a word dismisses; `nil` means the
    /// text has no view yet.
    @discardableResult func tap(_ text: LookupText, at point: LookupPoint?, segmented: SegmentedText?,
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
    func heldWord(in text: LookupText, at point: LookupPoint, segmented: SegmentedText?) -> WordSelection? {
        guard !suspended, let segmented, let index = point.wordIndex(text.viewRanges(segmented)),
              let word = text.word(token: index, in: segmented), word.entry != nil else { return nil }
        return word
    }

    /// Selects a token directly, as the accessibility actions do.
    func lookUp(token index: Int, in text: LookupText, segmented: SegmentedText) {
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
        if let id = word.transcriptPassage?.session, transcript != id {
            transcriptWords = []
            transcript = nil
            if transcripts[id] != nil {
                transcript = id
                collectTranscriptWords()
            }
        }
        didSelect(wasPresented)
    }

    /// Navigation supplies the transcript currently visible, or nil when reading elsewhere.
    public var shownTranscript: LookupTranscript? {
        didSet {
            transcripts = shownTranscript.map { [$0.id: $0.texts] } ?? [:]
            let shown = Set(shownTranscript?.texts.map(\.place) ?? [])
            forgetBlocks { if case .line = $0 { !shown.contains($0) } else { false } }
            transcriptGeneration += 1
            if let transcript, transcripts[transcript] != nil { collectTranscriptWords() }
            else { transcriptWords = [] }
        }
    }

    private func forgetBlocks(where forget: (LookupText.Place) -> Bool) {
        blocks = blocks.filter { key, _ in !key.contains(where: forget) }
    }

    /// Navigation supplies the host on screen, or nil when neither the reader nor a transcript is
    /// shown. A word whose host leaves the screen closes and is cleared, since nothing shows it.
    public var visibleHost: WordLookupHost? {
        didSet {
            if let host = presentingHost, host != visibleHost { clear() }
            if let host = afterDismiss?.host, host != visibleHost { runAfterDismiss() }
        }
    }

    /// Navigation reports whether the live transcript shows beside the reader, at regular width.
    /// Its words then open in the reader's definition. A transcript word open there closes when
    /// the column goes, since nothing shows its line any more.
    public var transcriptBesideReader = false {
        didSet {
            guard transcriptBesideReader != oldValue, case .transcript? = selection?.source else { return }
            clear()
        }
    }

    /// The host that shows the selection's definition: its source's own, except a transcript
    /// beside the reader, whose words the reader shows.
    private var presentingHost: WordLookupHost? {
        guard let host = selection?.source.host else { return nil }
        return host == .transcript && transcriptBesideReader ? .reader : host
    }

    /// Whether a transcript word's definition is open, wherever it shows. Following the live
    /// transcript pauses for it.
    public var transcriptWordPresented: Bool {
        guard isPresented, case .transcript? = selection?.source else { return false }
        return true
    }

    /// What `dismiss(then:)` runs once the host presenting the definition reports its sheet closed.
    @ObservationIgnored private var afterDismiss: (host: WordLookupHost, action: () -> Void)?

    /// Whether `host` shows its definition sheet now: only the selection's presenting host does.
    public func isPresented(in host: WordLookupHost) -> Bool {
        isPresented && presentingHost == host
    }

    /// Closes the definition, then runs `action`: at once when no host on screen is presenting it,
    /// otherwise when that host reports its sheet closed or leaves the screen.
    public func dismiss(then action: @escaping () -> Void) {
        let presenting = visibleHost.flatMap { isPresented(in: $0) ? $0 : nil }
        dismiss()
        guard let presenting else { return action() }
        afterDismiss = (presenting, action)
    }

    /// `host` reports that its definition sheet or panel has closed. The selection is cleared only
    /// when it belongs to that host: a hidden host's sheet can report closing after another word was
    /// chosen. A report while the word is still open in that host is a handover between the sheet
    /// and the panel, when the window crosses between compact and regular width, and changes nothing.
    public func sheetClosed(by host: WordLookupHost) {
        if presentingHost == host, !isPresented(in: host) { clear() }
        if afterDismiss?.host == host { runAfterDismiss() }
    }

    private func runAfterDismiss() {
        let action = afterDismiss?.action
        afterDismiss = nil
        action?()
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
        transcript = nil
        transcriptGeneration += 1
        transcriptWords = []
    }

    private func collectWords(in chapter: Chapter, request: Int) async {
        let collected = await knownWords(in: chapter.verses.map { .verse($0, in: nil) }) { request == chapterGeneration }
        guard let collected, request == chapterGeneration else { return }
        words = collected
    }

    /// Refreshes the selected transcript's words. Until the refresh finishes, the words before it still step.
    private func collectTranscriptWords() {
        guard let id = transcript, let lines = transcripts[id] else { return }
        transcriptGeneration += 1
        let request = transcriptGeneration
        Task {
            let collected = await knownWords(in: lines) { request == transcriptGeneration }
            guard let collected, request == transcriptGeneration else { return }
            transcriptWords = collected
        }
    }

    /// The words with a dictionary entry, in order. Nil once `current` says the request is stale.
    private func knownWords(in texts: [LookupText], while current: () -> Bool) async -> [StepWord]? {
        var collected: [StepWord] = []
        for text in texts {
            guard current() else { return nil }
            guard let segmented = await segmented(text) else { continue }
            for token in segmented.tokens where token.entry != nil {
                collected.append(StepWord(text: text, range: token.wordRange))
            }
        }
        return collected
    }

    private var stepWords: [StepWord] {
        selection?.transcriptPassage == nil ? words : transcriptWords
    }

    /// Where the selection sits among the words it steps through. Nil when its line has since been revised,
    /// even while the words collected before the revision are still being refreshed.
    private func currentWordIndex() -> Int? {
        guard let selection, isShown(selection.source, context: selection.context) else { return nil }
        return stepWords.firstIndex { $0.matches(selection) }
    }

    /// Whether a transcript line still reads as its view shows it now. Verses are not revised.
    private func isShown(_ source: WordSource, context: String) -> Bool {
        guard case .transcript(let passage) = source else { return true }
        return transcripts[passage.session]?.contains { $0.holds(source, context: context) } ?? false
    }

    /// Starts a step immediately; repeated steps while it waits are ignored.
    /// Returns the new selection, or nil when unavailable or superseded.
    @discardableResult public func step(by delta: Int) -> Task<WordSelection?, Never> {
        let words = stepWords
        guard !suspended, isPresented, !stepInFlight, let index = currentWordIndex(),
              (delta == -1 || delta == 1), words.indices.contains(index + delta),
              isShown(words[index + delta].text.source, context: words[index + delta].text.context) else { return Task { nil } }
        let word = words[index + delta]
        let previous = selection.map { LookupText.Place($0.source) }
        let request = generation
        stepInFlight = true
        return Task {
            defer { stepInFlight = false }
            let text = word.text
            guard let segmented = await segmented(text), request == generation,
                  isPresented, !suspended, !Task.isCancelled,
                  let current = selection, isShown(current.source, context: current.context),
                  isShown(text.source, context: text.context),
                  let token = segmented.tokens.firstIndex(where: { $0.wordRange == word.range && $0.entry != nil }),
                  let selected = text.word(token: token, in: segmented) else { return nil }
            select(selected)
            // A transcript may have scrolled away from its line, so every step there scrolls back to it.
            if selected.transcriptPassage != nil || LookupText.Place(selected.source) != previous {
                requestReveal(of: selected.source)
            }
            return selection
        }
    }
}

/// A known word that previous and next can step to.
private struct StepWord {
    let text: LookupText
    let range: Range<Int>

    /// The same word in the same text: a word on a line revised since it was chosen no longer matches.
    func matches(_ selection: WordSelection) -> Bool {
        range == selection.range && text.holds(selection)
    }
}
