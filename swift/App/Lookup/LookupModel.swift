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

struct PassageRevealRequest: Equatable {
    let passageID: String
    let id: Int
}

@Observable @MainActor final class LookupModel {
    enum Status: Equatable {
        case opening
        case ready
        case unavailable(String)
    }

    private(set) var status = Status.opening
    var selection: WordSelection? { session.selection }
    var isPresented: Bool {
        get { session.isPresented }
        set { session.isPresented = newValue }
    }
    var suspended = false {
        didSet { session.suspended = suspended; if suspended { endHold() } }
    }
    private(set) var reveal: RevealRequest?
    private(set) var passageReveal: PassageRevealRequest?
    var canSelectPrevious: Bool { session.canSelectPrevious }
    var canSelectNext: Bool { session.canSelectNext }
    private(set) var sections = SectionState(available: DefinitionSection.available(isChinese: true, aiEnabled: false))
    private(set) var aiTool = AITask.explain
    let ai: AISettingsModel
    let answers: AIAnswerLoader
    let images: ImageLookupLoader
    private(set) var peekWord: WordSelection?
    private(set) var peekDefinition: WordDefinition?
    private(set) var peekLocation = CGPoint.zero
    var sheetTop: CGFloat?
    private(set) var components: ComponentsLoadState?

    @ObservationIgnored private var dictionary: ChineseDictionary?
    private let componentsStore = Bundle.main
        .url(forResource: "dictionary", withExtension: "txt", subdirectory: "character_components")
        .map(CharacterComponentsStore.init(url:))
    @ObservationIgnored private lazy var session = makeSession()
    @ObservationIgnored private var afterDismiss: (() -> Void)?
    @ObservationIgnored private var revealCount = 0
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

    func openDictionary() {
        guard dictionary == nil, status == .opening, opening == nil else { return }
        opening = Task {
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

    @ObservationIgnored private var opening: Task<Void, Never>?
    private enum OpenError: Error { case missing, invalid }

    func loadComponentsIfNeeded() {
        guard components == nil else { return }
        loadComponents()
    }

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

    func entry(for text: String) async -> DictionaryEntry? {
        guard let dictionary, let word = ChineseWord(text) else { return nil }
        return try? await dictionary.lookup(word)
    }

    func componentEntry(for text: String) async -> ComponentEntry {
        switch status {
        case .opening: return .dictionaryLoading
        case .unavailable: return .dictionaryFailed
        case .ready: break
        }
        guard let dictionary else { return .dictionaryFailed }
        guard let word = ChineseWord(text) else { return .noEntry }
        do {
            return try await dictionary.lookup(word).map { .entry(lines: $0.standaloneLines) } ?? .noEntry
        } catch {
            return .dictionaryFailed
        }
    }

    func selectSection(_ section: DefinitionSection) {
        if section == .ai, sections.active != .ai { aiTool = .explain }
        sections.select(section)
    }

    func selectAITool(_ tool: AITask) { aiTool = tool }

    func segmented(_ verse: Verse) async -> SegmentedText? {
        await session.segmented(verse)
    }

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

    @discardableResult func dismissIfPresented() -> Bool {
        session.dismiss()
    }

    func dismiss(then action: @escaping () -> Void) {
        guard isPresented else { session.dismiss(); action(); return }
        afterDismiss = action
        session.dismiss()
    }

    func sheetDismissed() {
        sheetTop = nil
        session.clear()
        let action = afterDismiss
        afterDismiss = nil
        action?()
    }

    func clear() {
        endHold()
        session.clear()
    }

    func selectPrevious() { step(by: -1) }
    func selectNext() { step(by: 1) }

    func segmented(passage text: String) async -> SegmentedText? {
        await session.segmented(text: text)
    }

    func tap(_ point: CGPoint, in view: ChineseTextView?, passage: TranscriptSegment, session id: UUID, sessionTitle: String,
             segmented: SegmentedText?) -> Bool {
        guard !suspended else { return false }
        guard let view else { return dismissIfPresented() }
        if let segmented {
            guard let index = view.wordIndex(at: point, in: segmented.tokens.map(\.wordRange)) else { return dismissIfPresented() }
            let token = segmented.tokens[index]
            session.select(WordSelection(passage: passage, session: id, sessionTitle: sessionTitle, range: token.wordRange, entry: token.entry))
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
                WordSelection(passage: passage, session: id, sessionTitle: sessionTitle, range: segmented.tokens[index].wordRange,
                              entry: segmented.tokens[index].entry)
            })
        } else {
            session.select(WordSelection(passage: passage, session: id, sessionTitle: sessionTitle, range: character.range, entry: nil))
        }
        requestReveal(passage.id, for: view, at: point)
        return true
    }

    func heldWord(at point: CGPoint, in view: ChineseTextView, passage: TranscriptSegment, session id: UUID, sessionTitle: String,
                  segmented: SegmentedText?) -> WordSelection? {
        guard !suspended, let segmented,
              let index = view.wordIndex(at: point, in: segmented.tokens.map(\.wordRange)) else { return nil }
        let token = segmented.tokens[index]
        guard token.entry != nil else { return nil }
        return WordSelection(passage: passage, session: id, sessionTitle: sessionTitle, range: token.wordRange, entry: token.entry)
    }

    func lookUp(token index: Int, in passage: TranscriptSegment, session id: UUID, sessionTitle: String, segmented: SegmentedText) {
        guard segmented.tokens.indices.contains(index) else { return }
        let token = segmented.tokens[index]
        session.select(WordSelection(passage: passage, session: id, sessionTitle: sessionTitle, range: token.wordRange, entry: token.entry))
    }

    private func requestReveal(_ passageID: String, for view: UIView, at point: CGPoint) {
        guard let window = view.window, view.convert(point, to: window).y > window.bounds.height * 0.5 else { return }
        revealCount += 1
        passageReveal = PassageRevealRequest(passageID: passageID, id: revealCount)
    }

    func heldWord(at point: CGPoint, in view: ChineseTextView, verse: Verse, segmented: SegmentedText?,
                  offset: Int = 0) -> WordSelection? {
        guard !suspended, let segmented,
              let index = view.wordIndex(at: point, in: Self.words(segmented, offset: offset)) else { return nil }
        let token = segmented.tokens[index]
        guard token.entry != nil else { return nil }
        return WordSelection(verse: verse.reference, verseText: verse.text, range: token.wordRange,
                             text: segmented.substring(token.wordRange), entry: token.entry)
    }

    func canBeginHold(on word: WordSelection?) -> Bool {
        !suspended && PeekHold.shouldBegin(on: word)
    }

    func holdTouchDown() { hold.touchDown() }

    var holdConsumesTap: Bool { hold.consumesTap }

    @discardableResult func beginHold(on word: WordSelection, at location: CGPoint) -> PeekHoldChange {
        peekLocation = location
        return publish(hold.begin(on: word))
    }

    @discardableResult func moveHold(to word: WordSelection?, at location: CGPoint) -> PeekHoldChange {
        guard hold.isActive else { return .none }
        peekLocation = location
        return publish(hold.move(to: word))
    }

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

    private static func words(_ segmented: SegmentedText, offset: Int) -> [Range<Int>] {
        segmented.tokens.map { ($0.wordRange.lowerBound + offset)..<($0.wordRange.upperBound + offset) }
    }

    private static func character(in text: String, at offset: Int) -> (text: String, range: Range<Int>, isHan: Bool)? {
        var cursor = 0
        for scalar in text.unicodeScalars {
            let end = cursor + scalar.utf16.count
            if offset < end { return (String(scalar), cursor..<end, scalar.properties.isIdeographic) }
            cursor = end
        }
        return nil
    }

    private func requestReveal(_ verse: VerseReference, for view: UIView, at point: CGPoint) {
        guard let window = view.window else { return }
        let y = view.convert(point, to: window).y
        guard y > window.bounds.height * 0.5 else { return }
        revealCount += 1
        reveal = RevealRequest(verse: verse, id: revealCount)
    }
}
