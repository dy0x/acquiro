/// What one step of a hold did to the card.
public enum PeekHoldChange: Equatable, Sendable {
    case none
    /// A card appeared: the hold began on a word, or slid back onto one.
    case appeared
    /// The card moved to another word.
    case changed
    /// The finger slid off every word; the card and the mark are hidden until it finds one.
    case hidden
}

/// One hold on the reader's text, from touch-down to the next touch-down.
///
/// A hold begins only on a word with a dictionary entry, so holding punctuation, a gap or
/// an unsegmented verse leaves the touch to the scroll view and the verse's own tap, as
/// before holds existed. Once a hold has shown a card, the tap that ends it is swallowed
/// until the next touch-down: UIKit marks the long press ended before its action runs,
/// and SwiftUI's tap can end in between, so "the hold has ended" is not a safe test.
public struct PeekHold<Word: Equatable> {
    /// The word on the card, nil while no card shows.
    public private(set) var word: Word?
    /// True from the hold's start until it ends or is cancelled.
    public private(set) var isActive = false
    /// True from the start of a hold until the next touch-down.
    public private(set) var consumesTap = false

    public init() {}

    /// Whether a hold may begin with `word` under the finger.
    public static func shouldBegin(on word: Word?) -> Bool { word != nil }

    /// A finger touched the text. A new touch is never the end of an old hold.
    public mutating func touchDown() {
        if !isActive { consumesTap = false }
    }

    public mutating func begin(on word: Word) -> PeekHoldChange {
        isActive = true
        consumesTap = true
        self.word = word
        return .appeared
    }

    /// The finger moved over `word`, or over no word. Ignored once the hold has ended,
    /// so a late move after `end()` cannot bring the card back.
    public mutating func move(to word: Word?) -> PeekHoldChange {
        guard isActive, word != self.word else { return .none }
        let hadCard = self.word != nil
        self.word = word
        guard word != nil else { return .hidden }
        return hadCard ? .changed : .appeared
    }

    /// The finger lifted, or the hold was cancelled from outside. The release stays
    /// swallowed until the next touch-down.
    public mutating func end() {
        isActive = false
        word = nil
    }
}
