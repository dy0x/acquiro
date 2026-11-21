import AIKit
import BibleKit
import ComponentsKit
import DictionaryKit
import Foundation
import ImageSearchKit
import ListenKit
import LookupKit
import Observation
import SettingsKit
import UIKit

struct RevealRequest: Equatable {
    let verse: VerseReference
    let id: Int
}

/// Asks the transcript to scroll a passage clear of the sheet, as `RevealRequest` does a verse.
struct PassageRevealRequest: Equatable {
    let passageID: String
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
    var selection: WordSelection? { session.selection }
    /// Bound to the definition sheet.
    var isPresented: Bool {
        get { session.isPresented }
        set { session.isPresented = newValue }
    }
    /// True while another sheet that leaves the reader live is up; taps do not look up then.
    var suspended = false {
        didSet { session.suspended = suspended; if suspended { endHold() } }
    }
    /// Asks the chapter page to scroll a verse clear of the sheet. The counter makes a
    /// repeated request for the same verse still count as a change.
    private(set) var reveal: RevealRequest?
    /// The same for a transcript passage.
    private(set) var passageReveal: PassageRevealRequest?
    var canSelectPrevious: Bool { session.canSelectPrevious }
    var canSelectNext: Bool { session.canSelectNext }
    /// The section the sheet shows and the ones it offers. Opening the sheet goes back to
    /// Meaning; another word while it is open keeps the reader's choice, as in Flutter.
    private(set) var sections = SectionState(available: DefinitionSection.available(isChinese: true, aiEnabled: false))
    /// The AI tool shown in the AI section. Choosing AI in the picker starts on Explain, as
    /// Flutter's AI chip does; another word keeps the tool.
    private(set) var aiTool = AITask.explain
    /// The AI settings the AI section reads: the switch, the provider and its readiness.
    let ai: AISettingsModel
    /// The AI section's answers, from the app's one `AIService`.
    let answers: AIAnswerLoader
    /// The Images section's pictures, planned by the on-device model and searched online.
    let images: ImageLookupLoader
    /// The word held in the reader, shown in the floating card while the finger stays down
    /// (Flutter's `WordDefinitionOverlay`). Separate from `selection`: holding never opens
    /// the sheet or changes its word, and nothing stays marked after the finger lifts.
    private(set) var peekWord: WordSelection?
    /// The held word's definition, built once per word rather than on every finger move.
    private(set) var peekDefinition: WordDefinition?
    /// Where the holding finger is, in window coordinates. Only the card reads it, so
    /// moving the finger redraws the card and not every verse.
    private(set) var peekLocation = CGPoint.zero
    /// The top of the definition sheet in window coordinates while it is up, so the card
    /// stays in the part of the reader the sheet leaves visible.
    var sheetTop: CGFloat?
    /// The character components file for the Characters section. Nil until something asks
    /// for it; it loads once, off the main thread, and stays loaded. A load that finishes
    /// after the sheet closed only fills this in for next time.
    private(set) var components: ComponentsLoadState?

    @ObservationIgnored private var dictionary: ChineseDictionary?
    private let componentsStore = Bundle.main
        .url(forResource: "dictionary", withExtension: "txt", subdirectory: "character_components")
        .map(CharacterComponentsStore.init(url:))
    @ObservationIgnored private lazy var session = makeSession()
    @ObservationIgnored private var afterDismiss: (() -> Void)?
    @ObservationIgnored private var revealCount = 0
    /// Not observed: touch-downs change it, and no view draws from it.
    @ObservationIgnored private var hold = PeekHold<WordSelection>()

    init(ai: AISettingsModel, answers: AIAnswerLoader, images: ImageLookupLoader) {
        self.ai = ai
        self.answers = answers
        self.images = images
    }

    private func makeSession() -> WordLookupSession {
        WordLookupSession(
            cacheLimit: 3000,
            segment: { [weak self] text in
                guard let dictionary = self?.dictionary else { return nil }
                return try? await dictionary.segmented(text)
            },
            didSelect: { [weak self] wasPresented in
                guard let self else { return }
                let offered = DefinitionSection.available(isChinese: true, aiEnabled: ai.settings.premiumEnabled)
                if wasPresented { sections.moved(offering: offered) } else { sections.opened(offering: offered) }
            })
    }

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

    // MARK: Characters

    /// Starts loading the components file the first time it is needed. A failure stays
    /// on screen until the reader presses Retry, as in Flutter.
    func loadComponentsIfNeeded() {
        guard components == nil else { return }
        loadComponents()
    }

    /// Loads the components file; also Retry after a failure. Does nothing while it is
    /// loading or once it has loaded.
    func loadComponents() {
        switch components {
        case .loading?, .loaded?: return
        case .failed?, nil: break
        }
        guard let componentsStore else { components = .failed; return }
        components = .loading
        Task {
            do { components = .loaded(try await componentsStore.components()) } catch { components = .failed }
        }
    }

    /// The dictionary entry for one character or component, nil when there is none or
    /// the dictionary is not ready.
    func entry(for text: String) async -> DictionaryEntry? {
        guard let dictionary, let word = ChineseWord(text) else { return nil }
        return try? await dictionary.lookup(word)
    }

    /// What a tapped component's alert says about it, in Flutter's order of checks.
    func componentEntry(for text: String) async -> ComponentEntry {
        switch status {
        case .opening: return .dictionaryLoading
        case .unavailable: return .dictionaryFailed
        case .ready: break
        }
        guard let dictionary else { return .dictionaryFailed }
        // Strokes and some radicals are not Han script, so they cannot have an entry.
        guard let word = ChineseWord(text) else { return .noEntry }
        do {
            return try await dictionary.lookup(word).map { .entry(lines: $0.standaloneLines) } ?? .noEntry
        } catch {
            return .dictionaryFailed
        }
    }

    /// The reader picked a section in the sheet's picker.
    func selectSection(_ section: DefinitionSection) {
        if section == .ai, sections.active != .ai { aiTool = .explain }
        sections.select(section)
    }

    /// The reader picked a tool in the AI section.
    func selectAITool(_ tool: AITask) { aiTool = tool }

    /// The verse cut into words, from the cache or segmented on the dictionary's actor.
    func segmented(_ verse: Verse) async -> SegmentedText? {
        await session.segmented(verse)
    }

    // MARK: Taps

    /// Handles a tap at `point` in a verse's text view. Returns false when the tap was not on
    /// a word and nothing was dismissed, so the row can do its own tap (reveal the English).
    /// `offset` is where the verse's text starts in the view, which is not 0 in the
    /// paragraph layout, where one view holds several verses.
    func tap(_ point: CGPoint, in view: ChineseTextView?, verse: Verse, chapter: Chapter?, segmented: SegmentedText?,
             offset: Int = 0) -> Bool {
        guard !suspended else { return false }
        guard let view else { return dismissIfPresented() }
        if let segmented {
            let words = Self.words(segmented, offset: offset)
            guard let index = view.wordIndex(at: point, in: words) else { return dismissIfPresented() }
            session.select(token: index, in: verse, chapter: chapter, segmented: segmented)
            requestReveal(verse.reference, for: view, at: point)
            return true
        }
        // Not segmented: the dictionary is opening, failed, or this verse is still in flight.
        guard let index = view.characterIndex(at: point), index >= offset,
              let character = Self.character(in: verse.text, at: index - offset),
              character.isHan else { return dismissIfPresented() }
        if isReady {
            session.lookUp(in: verse, chapter: chapter) { [weak view] segmented in
                view?.wordIndex(at: point, in: Self.words(segmented, offset: offset))
            }
        } else {
            session.select(WordSelection(verse: verse.reference, verseText: verse.text, range: character.range, text: character.text, entry: nil))
        }
        requestReveal(verse.reference, for: view, at: point)
        return true
    }

    /// Closes the sheet if it is open. Returns whether it was.
    @discardableResult func dismissIfPresented() -> Bool {
        session.dismiss()
    }

    /// Closes the sheet, then runs `action` once it has gone, so another sheet can present.
    func dismiss(then action: @escaping () -> Void) {
        guard isPresented else { session.dismiss(); action(); return }
        afterDismiss = action
        session.dismiss()
    }

    /// Called by the sheet when it has finished dismissing.
    func sheetDismissed() {
        sheetTop = nil
        session.clear()
        let action = afterDismiss
        afterDismiss = nil
        action?()
    }

    /// Clears the selection without animation, for a chapter change.
    func clear() {
        endHold()
        session.clear()
    }

    func selectPrevious() { step(by: -1) }
    func selectNext() { step(by: 1) }

    // MARK: Transcript

    /// A transcript passage cut into words, shared by every view of the same text.
    func segmented(passage text: String) async -> SegmentedText? {
        await session.segmented(text: text)
    }

    /// `tap(_:in:verse:chapter:segmented:)` for a word in a Listen transcript passage. The
    /// selection carries only that passage as its context.
    func tap(_ point: CGPoint, in view: ChineseTextView?, passage: TranscriptSegment, session id: UUID,
             segmented: SegmentedText?) -> Bool {
        guard !suspended else { return false }
        guard let view else { return dismissIfPresented() }
        if let segmented {
            guard let index = view.wordIndex(at: point, in: segmented.tokens.map(\.wordRange)) else { return dismissIfPresented() }
            let token = segmented.tokens[index]
            session.select(WordSelection(passage: passage, session: id, range: token.wordRange, entry: token.entry))
            requestReveal(passage.id, for: view, at: point)
            return true
        }
        guard let offset = view.characterIndex(at: point),
              let character = Self.character(in: passage.text, at: offset),
              character.isHan else { return dismissIfPresented() }
        if isReady {
            session.lookUp(text: passage.text, tokenAt: { [weak view] segmented in
                view?.wordIndex(at: point, in: segmented.tokens.map(\.wordRange))
            }, selection: { segmented, index in
                WordSelection(passage: passage, session: id, range: segmented.tokens[index].wordRange,
                              entry: segmented.tokens[index].entry)
            })
        } else {
            session.select(WordSelection(passage: passage, session: id, range: character.range, entry: nil))
        }
        requestReveal(passage.id, for: view, at: point)
        return true
    }

    /// `heldWord(at:in:verse:segmented:)` for a transcript passage.
    func heldWord(at point: CGPoint, in view: ChineseTextView, passage: TranscriptSegment, session id: UUID,
                  segmented: SegmentedText?) -> WordSelection? {
        guard !suspended, let segmented,
              let index = view.wordIndex(at: point, in: segmented.tokens.map(\.wordRange)) else { return nil }
        let token = segmented.tokens[index]
        guard token.entry != nil else { return nil }
        return WordSelection(passage: passage, session: id, range: token.wordRange, entry: token.entry)
    }

    /// Selects a passage word directly, for its accessibility actions.
    func lookUp(token index: Int, in passage: TranscriptSegment, session id: UUID, segmented: SegmentedText) {
        guard segmented.tokens.indices.contains(index) else { return }
        let token = segmented.tokens[index]
        session.select(WordSelection(passage: passage, session: id, range: token.wordRange, entry: token.entry))
    }

    private func requestReveal(_ passageID: String, for view: UIView, at point: CGPoint) {
        guard let window = view.window, view.convert(point, to: window).y > window.bounds.height * 0.5 else { return }
        revealCount += 1
        passageReveal = PassageRevealRequest(passageID: passageID, id: revealCount)
    }

    // MARK: Hold

    /// The word with a dictionary entry at `point` in a verse's text view, for a hold.
    /// Nil on punctuation, on a word the dictionary lacks, and before the verse is segmented.
    func heldWord(at point: CGPoint, in view: ChineseTextView, verse: Verse, segmented: SegmentedText?,
                  offset: Int = 0) -> WordSelection? {
        guard !suspended, let segmented,
              let index = view.wordIndex(at: point, in: Self.words(segmented, offset: offset)) else { return nil }
        let token = segmented.tokens[index]
        guard token.entry != nil else { return nil }
        return WordSelection(verse: verse.reference, verseText: verse.text, range: token.wordRange,
                             text: segmented.substring(token.wordRange), entry: token.entry)
    }

    /// Whether a hold may start with `word` under the finger: only on a word, and not
    /// while another sheet has the reader. Otherwise the touch stays an ordinary touch.
    func canBeginHold(on word: WordSelection?) -> Bool {
        !suspended && PeekHold.shouldBegin(on: word)
    }

    /// A finger touched a verse's text.
    func holdTouchDown() { hold.touchDown() }

    /// True from the start of a hold that showed a card until the next touch-down, so the
    /// release is never also a tap (see `PeekHold`).
    var holdConsumesTap: Bool { hold.consumesTap }

    @discardableResult func beginHold(on word: WordSelection, at location: CGPoint) -> PeekHoldChange {
        peekLocation = location
        return publish(hold.begin(on: word))
    }

    /// The finger moved to `location` (window coordinates), over `word` or over no word.
    @discardableResult func moveHold(to word: WordSelection?, at location: CGPoint) -> PeekHoldChange {
        guard hold.isActive else { return .none }
        peekLocation = location
        return publish(hold.move(to: word))
    }

    /// The finger lifted or the hold was cancelled: the card and the mark go at once, and
    /// later moves of the same touch are ignored.
    func endHold() {
        hold.end()
        publish(.hidden)
    }

    @discardableResult private func publish(_ change: PeekHoldChange) -> PeekHoldChange {
        if peekWord != hold.word {
            peekWord = hold.word
            peekDefinition = hold.word.flatMap { word in word.entry.map { WordDefinition(entry: $0, selectedText: word.text, inBible: word.inBible) } }
        }
        return change
    }

    // MARK: Selection

    /// Selects a word directly, for the verse's accessibility actions.
    func lookUp(token index: Int, in verse: Verse, chapter: Chapter?, segmented: SegmentedText) {
        session.select(token: index, in: verse, chapter: chapter, segmented: segmented)
    }

    private func step(by delta: Int) {
        let previous = selection?.verse
        let work = session.step(by: delta)
        Task {
            guard let selected = await work.value else { return }
            if let verse = selected.verse, verse != previous {
                revealCount += 1
                reveal = RevealRequest(verse: verse, id: revealCount)
            }
        }
    }

    /// A verse's word ranges where the verse starts `offset` into its text view.
    private static func words(_ segmented: SegmentedText, offset: Int) -> [Range<Int>] {
        segmented.tokens.map { ($0.wordRange.lowerBound + offset)..<($0.wordRange.upperBound + offset) }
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
