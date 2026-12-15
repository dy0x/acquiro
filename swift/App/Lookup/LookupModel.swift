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

@Observable @MainActor final class LookupModel {
    enum Status: Equatable {
        case opening
        case ready
        case unavailable(String)
    }

    private(set) var status = Status.opening
    /// Another sheet covers the reading text: taps, holds and steps do nothing.
    var suspended = false {
        didSet { session.suspended = suspended; if suspended { endHold() } }
    }
    private(set) var sections = SectionState(available: DefinitionSection.available(isChinese: true, aiEnabled: false))
    private(set) var aiTool = AITask.explain
    let ai: AISettingsModel
    let answers: AIAnswerLoader
    let images: ImageLookupLoader
    private(set) var peekWord: WordSelection?
    private(set) var peekDefinition: WordDefinition?
    private(set) var peekLocation = CGPoint.zero
    var sheetTop: CGFloat?
    /// The definition side panel's frame in the window while it shows, so floating controls can
    /// stay clear of it on whichever side it is.
    var panelFrame: CGRect?
    private(set) var components: ComponentsLoadState?

    @ObservationIgnored private var dictionary: ChineseDictionary?
    private let componentsStore = Bundle.main
        .url(forResource: "dictionary", withExtension: "txt", subdirectory: "character_components")
        .map(CharacterComponentsStore.init(url:))
    /// The selection, which host presents it, stepping and dismissal.
    @ObservationIgnored private(set) lazy var session = makeSession()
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

    func selectSection(_ section: DefinitionSection) {
        if section == .ai, sections.active != .ai { aiTool = .explain }
        sections.select(section)
    }

    func selectAITool(_ tool: AITask) { aiTool = tool }

    /// The word a text view highlights: the one under a held finger, or else the selection.
    var markedWord: WordSelection? { peekWord ?? session.selection }

    func block(for texts: [LookupText]) -> LookupBlock {
        session.block(for: texts)
    }

    /// False when the point is not on a word and no sheet was open to close.
    func tap(_ point: CGPoint, in view: ChineseTextView?, block: LookupBlock) -> Bool {
        block.tap(at: view.map { Self.lookupPoint(point, in: $0) }, dictionaryReady: isReady).isHandled
    }

    func heldWord(at point: CGPoint, in view: ChineseTextView, block: LookupBlock) -> WordSelection? {
        block.heldWord(at: Self.lookupPoint(point, in: view))
    }

    func sheetClosed(by host: WordLookupHost) {
        session.sheetClosed(by: host)
        if !session.isPresented { sheetTop = nil }
    }

    func clear() {
        endHold()
        session.clear()
    }

    /// The reader shows another page: the definition closes and other chapters' blocks are forgotten.
    func pageChanged(to page: ReaderPage?) {
        clear()
        if case .chapter(let reference)? = page { session.showChapter(reference) } else { session.showChapter(nil) }
    }

    @ObservationIgnored private var cachedTranscript: LookupTranscript?
    @ObservationIgnored private var cachedTranscriptTitle = ""

    func transcript(lines: TranscriptLines, session id: UUID, title: String) -> LookupTranscript {
        if let cachedTranscript, cachedTranscript.id == id,
           cachedTranscript.lines == lines, cachedTranscriptTitle == title { return cachedTranscript }
        let value = LookupTranscript(lines: lines, session: id, title: title)
        cachedTranscript = value
        cachedTranscriptTitle = title
        return value
    }

    /// Navigation reports the host on screen, the transcript it shows, if any, and whether that
    /// transcript is beside the reader, whenever any of them changes.
    func followNavigation(_ source: @escaping @MainActor () -> LookupScreen) {
        // Only navigation is tracked, not what the session reads while it applies the report.
        let shown = withObservationTracking(source) { [weak self] in
            Task { @MainActor in self?.followNavigation(source) }
        }
        session.shownTranscript = shown.transcript
        session.visibleHost = shown.host
        session.transcriptBesideReader = shown.besideReader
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
            peekDefinition = hold.word?.definition
        }
        return change
    }

    private static func lookupPoint(_ point: CGPoint, in view: ChineseTextView) -> LookupPoint {
        LookupPoint(window: view.window.map { (y: Double(view.convert(point, to: $0).y), height: Double($0.bounds.height)) },
                    characterIndex: { [weak view] in view?.characterIndex(at: point) },
                    nearestCharacterIndex: { [weak view] in view?.nearestCharacterIndex(at: point) },
                    wordIndex: { [weak view] words in view?.wordIndex(at: point, in: words) })
    }
}

/// What navigation shows of Word lookup: the host on screen, the transcript it shows and whether
/// that transcript is a column beside the reader.
struct LookupScreen {
    var host: WordLookupHost?
    var transcript: LookupTranscript?
    var besideReader = false
}
