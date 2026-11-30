import DictionaryKit
import Foundation
import Observation

/// Word lookup in one text view: the lookup texts it draws, which is one verse, one transcript
/// line, or the verses of a paragraph at their offsets. It segments them, says where their pinyin
/// and highlight are drawn, turns a tap or hold into a word, and lists the words the accessibility
/// actions offer. `WordLookupSession.block(for:)` makes and keeps them.
@Observable @MainActor public final class LookupBlock: Identifiable {
    /// New for each block, so a view whose block was forgotten and made again segments it again.
    public let id = UUID()
    /// One known word, as an accessibility action offers it.
    public struct Word: Identifiable, Hashable, Sendable {
        public let id: Int
        public let text: String
        let textIndex: Int
        let token: Int
    }

    /// What the view draws now. A transcript line's text changes while the block stays the same.
    @ObservationIgnored public internal(set) var texts: [LookupText]
    @ObservationIgnored private weak var session: WordLookupSession?
    /// The newest segmentation to arrive for each text, which may be for text it no longer reads.
    private var shown: [SegmentedText?]
    /// The text each text's newest segmentation request is for.
    @ObservationIgnored private var latest: [String?]

    init(_ texts: [LookupText], session: WordLookupSession) {
        self.texts = texts
        self.session = session
        shown = texts.map { session.cachedSegmentation($0.context) }
        latest = texts.map { _ in nil }
    }

    /// The words of text `index` as it reads now, once its segmentation has arrived.
    func segmented(_ index: Int) -> SegmentedText? {
        shown[index].flatMap { $0.text == texts[index].context ? $0 : nil }
    }

    /// Segments every text that has no segmentation for what it reads now, trying once more if
    /// that fails, since a verse or a final line never changes to start another attempt. Only a
    /// text's newest request is kept, so a slower one for earlier text cannot replace it.
    public func segment() async {
        for index in texts.indices {
            let text = texts[index].context
            latest[index] = text
            guard segmented(index) == nil, let session else { continue }
            var result = await session.segmented(text)
            if result == nil, latest[index] == text { result = await session.segmented(text) }
            guard let result, latest[index] == text else { continue }
            shown[index] = result
        }
    }

    /// The pinyin of every text, where the view draws it.
    public var pinyin: [PinyinAnnotation] {
        texts.indices.flatMap { index in
            (segmented(index)?.pinyin ?? []).map { $0.shifted(by: texts[index].offset) }
        }
    }

    /// Where the view draws `word`, if it was chosen in one of these texts as it reads now.
    public func highlight(of word: WordSelection?) -> Range<Int>? {
        guard let word, let text = texts.first(where: { $0.holds(word) }) else { return nil }
        return (word.range.lowerBound + text.offset)..<(word.range.upperBound + text.offset)
    }

    /// The known words, in order.
    public var words: [Word] {
        var words: [Word] = []
        for index in texts.indices {
            guard let segmented = segmented(index) else { continue }
            for (token, value) in segmented.tokens.enumerated() where value.entry != nil {
                words.append(Word(id: words.count, text: segmented.substring(value.wordRange), textIndex: index, token: token))
            }
        }
        return words
    }

    /// Selects the word under the point, as `WordLookupSession` describes for one text. A point
    /// outside every text, or a view not yet drawn (`nil`), dismisses.
    @discardableResult public func tap(at point: LookupPoint?, dictionaryReady: Bool) -> LookupTap {
        guard let session else { return .missed(dismissed: false) }
        let index = point.flatMap(textIndex(at:))
        return session.tap(texts[index ?? 0], at: index == nil ? nil : point, segmented: index.flatMap(segmented),
                           dictionaryReady: dictionaryReady)
    }

    /// The known word under a held finger, for the hold card.
    public func heldWord(at point: LookupPoint) -> WordSelection? {
        guard let session, let index = textIndex(at: point) else { return nil }
        return session.heldWord(in: texts[index], at: point, segmented: segmented(index))
    }

    /// Selects a word directly, as the accessibility actions do.
    public func lookUp(_ word: Word) {
        guard texts.indices.contains(word.textIndex), let segmented = segmented(word.textIndex) else { return }
        session?.lookUp(token: word.token, in: texts[word.textIndex], segmented: segmented)
    }

    /// The text a point is in, by the character nearest it. In a paragraph the space after a verse
    /// belongs to that verse, and anything else between verses, such as a verse number, to the
    /// verse it comes before.
    private func textIndex(at point: LookupPoint) -> Int? {
        guard texts.count > 1 else { return 0 }
        return point.nearestCharacterIndex().map { index in
            texts.firstIndex { index <= $0.offset + $0.context.utf16.count } ?? texts.count - 1
        }
    }
}
