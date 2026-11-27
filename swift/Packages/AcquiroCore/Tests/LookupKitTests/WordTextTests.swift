import BibleKit
@testable import DictionaryKit
import Foundation
import ListenKit
import LookupKit
import Testing

/// 𠀀 sits outside the Basic Multilingual Plane, so it takes two UTF-16 units.
private let text = "神𠀀爱"

private func segments(_ text: String) -> SegmentedText {
    var offset = 0
    let tokens = text.unicodeScalars.map { scalar -> LookupToken in
        let range = offset..<(offset + scalar.utf16.count)
        offset = range.upperBound
        let entry = try! JSONDecoder().decode(DictionaryEntry.self, from: Data(
            "{\"term\":\"\(scalar)\",\"senses\":[{\"reading\":\"\",\"glosses\":[\"fixture\"]}],\"frequencies\":[]}".utf8))
        return LookupToken(range: range, wordRange: range, entry: entry)
    }
    return SegmentedText(text: text, tokens: tokens)
}

private func verse() throws -> Verse {
    struct Parser: BibleParser {
        func parse(_ data: Data) throws -> [ParsedVerse] {
            BookID.allCases.map { ParsedVerse(book: $0, chapter: 1, number: 1, rawText: text, text: text) }
        }
    }
    return try #require(Bible(data: Data(), version: .cuv, parser: Parser()).books.first?.chapters.first?.verses.first)
}

@Suite @MainActor struct WordTextTests {
    @Test func verseWordsAfterACharacterOutsideTheBMPReadTheirOwnText() async throws {
        let verse = try verse()
        let session = WordLookupSession(segment: { segments($0) })
        let segmented = try #require(await session.segmented(verse))
        session.select(token: 1, in: verse, chapter: nil, segmented: segmented)
        #expect(session.selection?.text == "𠀀")
        #expect(session.selection?.range == 1..<3)
        session.select(token: 2, in: verse, chapter: nil, segmented: segmented)
        #expect(session.selection?.text == "爱")
        #expect(session.selection?.range == 3..<4)
    }

    @Test func passageWordsAfterACharacterOutsideTheBMPReadTheirOwnText() async throws {
        let passage = try #require(TranscriptSegment(id: "s1", text: text, startMs: 0, endMs: 1000, isFinal: true))
        let session = WordLookupSession(segment: { segments($0) })
        let make: @MainActor (SegmentedText, Int) -> WordSelection? = { segmented, index in
            WordSelection(passage: passage, session: UUID(), sessionTitle: "", range: segmented.tokens[index].wordRange,
                          entry: segmented.tokens[index].entry)
        }
        await session.lookUp(text: passage.text, tokenAt: { _ in 1 }, selection: make).value
        #expect(session.selection?.text == "𠀀")
        await session.lookUp(text: passage.text, tokenAt: { _ in 2 }, selection: make).value
        #expect(session.selection?.text == "爱")
        #expect(session.selection?.range == 3..<4)
    }
}
