import AIKit
import ComponentsKit
import DictionaryKit
import Foundation
import ImageSearchKit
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
    var selection: WordSelection? { session.selection }
    var isPresented: Bool {
        get { session.isPresented }
        set { session.isPresented = newValue }
    }
    var suspended = false {
        didSet { session.suspended = suspended; if suspended { endHold() } }
    }
    var reveal: LookupReveal? { session.reveal }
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

    func segmented(_ text: LookupText) async -> SegmentedText? {
        await session.segmented(text)
    }

    /// False when the point is not on a word and no sheet was open to close.
    func tap(_ point: CGPoint, in view: ChineseTextView?, text: LookupText, segmented: SegmentedText?) -> Bool {
        session.tap(text, at: view.map { Self.lookupPoint(point, in: $0) }, segmented: segmented, dictionaryReady: isReady).isHandled
    }

    func heldWord(at point: CGPoint, in view: ChineseTextView, text: LookupText, segmented: SegmentedText?) -> WordSelection? {
        session.heldWord(in: text, at: Self.lookupPoint(point, in: view), segmented: segmented)
    }

    func lookUp(token index: Int, in text: LookupText, segmented: SegmentedText) {
        session.lookUp(token: index, in: text, segmented: segmented)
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

    private func step(by delta: Int) {
        _ = session.step(by: delta)
    }

    private static func lookupPoint(_ point: CGPoint, in view: ChineseTextView) -> LookupPoint {
        LookupPoint(window: view.window.map { (y: Double(view.convert(point, to: $0).y), height: Double($0.bounds.height)) },
                    characterIndex: { [weak view] in view?.characterIndex(at: point) },
                    wordIndex: { [weak view] words in view?.wordIndex(at: point, in: words) })
    }
}
